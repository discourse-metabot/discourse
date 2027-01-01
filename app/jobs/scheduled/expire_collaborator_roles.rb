# frozen_string_literal: true

module Jobs
  # Access ends at `expires_at` by itself; this takes the row away and logs it.
  class ExpireCollaboratorRoles < ::Jobs::Scheduled
    every 1.hour

    def execute(_args)
      role_ids = CollaboratorRoleAssignment.expired.distinct.pluck(:collaborator_role_id)
      CollaboratorRole
        .where(id: role_ids)
        .find_each do |role|
          before = role.log_details
          role.assignments.expired.delete_all
          role.log_change(Discourse.system_user, before)
        end
    end
  end
end
