# frozen_string_literal: true

class CreateCollaboratorRoles < ActiveRecord::Migration[8.0]
  def change
    create_table :collaborator_roles do |t|
      t.string :name, null: false, limit: 100
      t.string :description, limit: 500
      t.integer :created_by_id
      t.timestamps
    end
    add_index :collaborator_roles, "lower(name)", unique: true

    create_table :collaborator_role_permissions do |t|
      t.bigint :collaborator_role_id, null: false
      t.string :permission, null: false, limit: 100
      # NULL covers every target, an empty array none.
      t.bigint :target_ids, array: true
      t.timestamps
    end
    add_index :collaborator_role_permissions,
              %i[collaborator_role_id permission],
              unique: true,
              name: "idx_collaborator_role_permissions_unique"

    create_table :collaborator_role_assignments do |t|
      t.bigint :collaborator_role_id, null: false
      t.integer :user_id, null: false
      t.integer :assigned_by_id
      t.timestamps
    end
    add_index :collaborator_role_assignments,
              %i[user_id collaborator_role_id],
              unique: true,
              name: "idx_collaborator_role_assignments_unique"
    add_index :collaborator_role_assignments, :collaborator_role_id

    create_table :collaborator_permission_uses do |t|
      t.integer :user_id, null: false
      t.string :permission, null: false, limit: 100
      t.date :used_on, null: false
      t.integer :uses, null: false, default: 1
      t.datetime :last_used_at, null: false
    end
    add_index :collaborator_permission_uses,
              %i[user_id permission used_on],
              unique: true,
              name: "idx_collaborator_permission_uses_unique"
  end
end
