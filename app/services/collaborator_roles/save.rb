# frozen_string_literal: true

# Creates or updates a role with its permissions and the people who have it.
class CollaboratorRoles::Save
  include Service::Base

  params do
    attribute :id, :integer
    attribute :name, :string
    attribute :description, :string
    attribute :usernames, :array, default: -> { [] }
    attribute :permissions, default: -> { [] }

    validates :name, presence: true, length: { maximum: 100 }
    validates :description, length: { maximum: 500 }
    validates :usernames, length: { maximum: 500 }
  end

  policy :current_user_is_admin
  model :role
  model :users, optional: true
  policy :all_users_found
  policy :permissions_known

  transaction do
    step :save_role
    step :save_permissions
    step :save_assignments
    step :log
  end

  private

  def current_user_is_admin(guardian:)
    guardian.is_admin?
  end

  def fetch_role(params:, guardian:)
    role = params.id ? CollaboratorRole.find_by(id: params.id) : CollaboratorRole.new
    role&.assign_attributes(name: params.name, description: params.description.presence)
    role.created_by = guardian.user if role&.new_record?
    role
  end

  def fetch_users(params:)
    User.human_users.where(username_lower: usernames(params)).to_a
  end

  def all_users_found(params:, users:)
    users.size == usernames(params).size
  end

  def permissions_known(params:)
    params.permissions.all? { CollaboratorPermissions.find(_1[:id]) }
  end

  def usernames(params)
    params.usernames.map { User.normalize_username(_1) }.uniq
  end

  def save_role(role:)
    context[:is_new] = role.new_record?
    context[:before] = role.new_record? ? {} : snapshot(CollaboratorRole.find(role.id))
    role.save!
  end

  # Those of plugins that are off stay as they were.
  def save_permissions(role:, params:)
    role.permissions.where(permission: CollaboratorPermissions.all.map(&:id)).delete_all
    params
      .permissions
      .uniq { _1[:id] }
      .each do |permission|
        target_ids = permission[:target_ids]
        target_ids = nil if CollaboratorPermissions.find(permission[:id]).targets.nil?
        role.permissions.create!(
          permission: permission[:id],
          target_ids: target_ids && Array(target_ids).map(&:to_i).uniq,
        )
      end
  end

  def save_assignments(role:, users:, guardian:)
    users = users.to_a
    role.assignments.where.not(user_id: users.map(&:id)).delete_all
    existing = role.assignments.pluck(:user_id)
    users
      .reject { existing.include?(_1.id) }
      .each { role.assignments.create!(user: _1, assigned_by: guardian.user) }
  end

  def log(role:, guardian:)
    after = snapshot(role.reload)
    return if after == context[:before]
    StaffActionLogger.new(guardian.user).log_custom(
      context[:is_new] ? "create_collaborator_role" : "update_collaborator_role",
      subject: role.name,
      previous_value: context[:before].to_json,
      new_value: after.to_json,
    )
  end

  def snapshot(role)
    {
      name: role.name,
      description: role.description,
      permissions:
        role.permissions.order(:permission).to_h { [_1.permission, _1.target_ids || "all"] },
      people: role.users.order(:username_lower).pluck(:username),
    }
  end
end
