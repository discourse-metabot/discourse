# frozen_string_literal: true

class ExtendCollaboratorRoleAssignments < ActiveRecord::Migration[8.0]
  def up
    # A row is for a person, a bot or a group.
    change_column_null :collaborator_role_assignments, :user_id, true
    add_column :collaborator_role_assignments, :group_id, :integer
    add_column :collaborator_role_assignments, :expires_at, :datetime
    add_index :collaborator_role_assignments,
              %i[group_id collaborator_role_id],
              unique: true,
              where: "group_id IS NOT NULL",
              name: "idx_collaborator_role_assignments_group"
    add_index :collaborator_role_assignments, :expires_at, where: "expires_at IS NOT NULL"

    add_column :collaborator_role_permissions, :denied_names, :string, array: true
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
