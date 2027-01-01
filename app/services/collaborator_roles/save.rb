# frozen_string_literal: true

# Creates or updates a role and what it lets people do. Who has it is
# CollaboratorRoles::UpdatePeople's.
class CollaboratorRoles::Save
  include Service::Base

  params do
    attribute :id, :integer
    attribute :name, :string
    attribute :description, :string
    attribute :permissions, default: -> { [] }

    validates :name, presence: true, length: { maximum: 100 }
    validates :description, length: { maximum: 500 }
  end

  policy :current_user_is_admin
  model :role
  policy :permissions_known

  transaction do
    step :save_role
    step :save_permissions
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

  def permissions_known(params:)
    params.permissions.all? do |held|
      permission = CollaboratorPermissions.find(held[:id])
      permission && (held[:scope].blank? || permission.scopes.include?(held[:scope]))
    end
  end

  def save_role(role:)
    context[:before] = role.persisted? ? CollaboratorRole.find(role.id).log_details : nil
    role.save!
  end

  # Those of plugins that are off stay as they were.
  def save_permissions(role:, params:)
    role.permissions.where(permission: CollaboratorPermissions.all.map(&:id)).delete_all
    params
      .permissions
      .uniq { _1[:id] }
      .each { |held| role.permissions.create!(permission: held[:id], **limit(held)) }
  end

  def limit(held)
    permission = CollaboratorPermissions.find(held[:id])
    targets = held[:target_ids]
    return {} if permission.targets.nil?
    return { target_ids: targets && Array(targets).map(&:to_i).uniq } if !permission.custom_scopes?
    scope = held[:scope].presence || permission.scopes.first
    {
      scope:,
      target_names: scope == "all" ? nil : Array(targets).map(&:to_s).uniq,
      # Only the default scope has anything to take away from.
      denied_names:
        scope == permission.scopes.first ? Array(held[:denied_ids]).map(&:to_s).uniq : nil,
    }
  end

  def log(role:, guardian:)
    role.log_change(guardian.user, context[:before])
  end
end
