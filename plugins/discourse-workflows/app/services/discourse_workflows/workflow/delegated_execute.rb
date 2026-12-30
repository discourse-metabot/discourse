# frozen_string_literal: true

module DiscourseWorkflows
  # Spike: runs a workflow someone's role lets them run. Always the published
  # version, from its manual trigger, without input: nothing the caller sends
  # reaches the workflow.
  class Workflow::DelegatedExecute
    include Service::Base

    params do
      attribute :workflow_id, :integer
      validates :workflow_id, presence: true
    end

    policy :workflows_enabled, class_name: Policy::WorkflowsEnabled
    model :workflow
    policy :can_run_workflow
    model :published_trigger
    step :enqueue_workflow

    private

    def fetch_workflow(params:)
      DelegableWorkflows.runnable.find_by(id: params.workflow_id)
    end

    def can_run_workflow(guardian:, workflow:)
      guardian.has_collaborator_permission?("workflows.run", workflow)
    end

    def fetch_published_trigger(workflow:)
      Workflow::Action::FindPublishedTriggers.call(
        trigger_type: DelegableWorkflows::TRIGGER,
        filter: ->(published_trigger) { published_trigger.workflow.id == workflow.id },
      ).first
    end

    def enqueue_workflow(published_trigger:, workflow:, guardian:)
      guardian.log_collaborator_use("workflows.run", workflow)
      TriggerDispatcher.enqueue(published_trigger, trigger_data: {}, user_id: guardian.user.id)
    end
  end
end
