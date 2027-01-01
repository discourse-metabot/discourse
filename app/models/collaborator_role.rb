# frozen_string_literal: true

# Spike: a named set of permissions an admin delegates to people who work on
# the community without being staff. See CollaboratorPermissions for what can
# be delegated.
class CollaboratorRole < ActiveRecord::Base
  belongs_to :created_by, class_name: "User", optional: true
  has_many :permissions, class_name: "CollaboratorRolePermission", dependent: :delete_all
  has_many :assignments, class_name: "CollaboratorRoleAssignment", dependent: :delete_all
  has_many :active_assignments, -> { active }, class_name: "CollaboratorRoleAssignment"
  has_many :users, through: :active_assignments
  has_many :groups, through: :active_assignments

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { case_sensitive: false }
  validates :description, length: { maximum: 500 }

  before_validation { self.name = name&.strip }

  # What the staff action log keeps of a role.
  def log_details
    {
      name:,
      description:,
      permissions: permissions.order(:permission).to_h { [_1.permission, _1.log_details] },
      people: assignments.includes(:user).filter_map { _1.user&.username }.sort,
      groups: assignments.includes(:group).filter_map { _1.group&.name }.sort,
      ends: assignments.select(&:expires_at).to_h { [_1.name, _1.expires_at] },
    }
  end

  def log_change(actor, before)
    after = reload.log_details
    return if after == before
    StaffActionLogger.new(actor).log_custom(
      before ? "update_collaborator_role" : "create_collaborator_role",
      subject: name,
      previous_value: before.to_json,
      new_value: after.to_json,
    )
  end
end
