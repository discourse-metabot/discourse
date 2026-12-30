# frozen_string_literal: true

class CollaboratorRolePermission < ActiveRecord::Base
  belongs_to :collaborator_role

  validates :permission, presence: true, uniqueness: { scope: :collaborator_role_id }
end
