# frozen_string_literal: true

class AddScopeToCollaboratorRolePermissions < ActiveRecord::Migration[8.0]
  def change
    # For permissions with scopes of their own, such as the tables reports can
    # read. The others only have target_ids.
    add_column :collaborator_role_permissions, :scope, :string, limit: 50
    add_column :collaborator_role_permissions, :target_names, :string, array: true
  end
end
