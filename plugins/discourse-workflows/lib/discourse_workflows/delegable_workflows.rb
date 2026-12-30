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

    def self.as_targets(workflows)
      workflows.map { { id: _1.id, name: _1.name } }
    end
    private_class_method :as_targets
  end
end
