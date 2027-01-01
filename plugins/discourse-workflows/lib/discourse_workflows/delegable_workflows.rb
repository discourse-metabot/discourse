# frozen_string_literal: true

module DiscourseWorkflows
  # The workflows a role can be limited to (CollaboratorPermissions): published
  # ones with a manual trigger.
  module DelegableWorkflows
    TRIGGER = "trigger:manual"

    def self.runnable
      Workflow
        .published
        .includes(:active_version)
        .joins(:workflow_dependencies)
        .where(
          "discourse_workflows_workflow_dependencies.workflow_version_id = " \
            "discourse_workflows_workflows.active_version_id",
        )
        .where(
          discourse_workflows_workflow_dependencies: {
            dependency_type: "node_type",
            dependency_key: TRIGGER,
          },
        )
        .distinct
        .order(:name)
    end

    def self.search(term)
      scope = runnable
      scope = scope.filter_by_name(term) if term.present?
      as_targets(scope.limit(30))
    end

    def self.named(ids)
      as_targets(runnable.where(id: ids))
    end

    # Published workflows with a step that acts as this user. Those that work out
    # who to act as while running can't be told.
    def self.acting_as(user)
      Workflow
        .published
        .includes(:active_version)
        .select do |workflow|
          workflow.published_nodes.any? do |node|
            node.dig("parameters", "actor_username").to_s.casecmp?(user.username)
          end
        end
        .map do
          { id: _1.id, name: _1.name, url: "/admin/plugins/discourse-workflows/workflows/#{_1.id}" }
        end
    end

    def self.as_targets(workflows)
      workflows.map { { id: _1.id, name: _1.name } }
    end
    private_class_method :as_targets
  end
end
