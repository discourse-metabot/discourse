# frozen_string_literal: true

class CollaboratorRoleAssignment < ActiveRecord::Base
  belongs_to :collaborator_role
  belongs_to :user
  belongs_to :assigned_by, class_name: "User", optional: true

  validates :user_id, uniqueness: { scope: :collaborator_role_id }
end
