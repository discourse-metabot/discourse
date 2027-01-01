# frozen_string_literal: true

class ExtendCollaboratorRoleAssignments < ActiveRecord::Migration[8.0]
  def up
    add_column :collaborator_role_assignments, :expires_at, :datetime
    add_index :collaborator_role_assignments, :expires_at, where: "expires_at IS NOT NULL"

    add_column :collaborator_role_permissions, :denied_names, :string, array: true
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
