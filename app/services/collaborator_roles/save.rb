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
    params.permissions.all? { CollaboratorPermissions.find(_1[:id]) }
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
      .each do |permission|
        target_ids = permission[:target_ids]
        target_ids = nil if CollaboratorPermissions.find(permission[:id]).targets.nil?
        role.permissions.create!(
          permission: permission[:id],
          target_ids: target_ids && Array(target_ids).map(&:to_i).uniq,
        )
      end
  end

  def log(role:, guardian:)
    role.log_change(guardian.user, context[:before])
  end
end
