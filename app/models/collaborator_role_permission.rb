# frozen_string_literal: true

class CollaboratorRolePermission < ActiveRecord::Base
  belongs_to :collaborator_role

  # What the staff action log keeps of it.
  def log_details
    return { scope:, targets: target_names || [], denied: denied_names || [] } if scope
    target_ids || "all"
  end

  validates :permission, presence: true, uniqueness: { scope: :collaborator_role_id }
end
