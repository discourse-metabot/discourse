# frozen_string_literal: true

# Spike: a named set of permissions an admin delegates to people who work on
# the community without being staff. See CollaboratorPermissions for what can
# be delegated.
class CollaboratorRole < ActiveRecord::Base
  belongs_to :created_by, class_name: "User", optional: true
  has_many :permissions, class_name: "CollaboratorRolePermission", dependent: :delete_all
  has_many :assignments, class_name: "CollaboratorRoleAssignment", dependent: :delete_all
  has_many :users, through: :assignments

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { case_sensitive: false }
  validates :description, length: { maximum: 500 }

  before_validation { self.name = name&.strip }
end
