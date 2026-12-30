# frozen_string_literal: true

module DiscourseWorkflows
  # Spike: the published workflows a role lets someone run by hand. They see
  # names and descriptions, never nodes, credentials or execution data.
  class DelegatedRunsController < ::ApplicationController
    requires_plugin DiscourseWorkflows::PLUGIN_NAME
    requires_login

    def index
      ids = current_user.collaborator_grants.target_ids("workflows.run")
      workflows = DelegableWorkflows.runnable
      workflows = workflows.where(id: ids) if ids
      last_runs =
        Execution.where(workflow_id: workflows.map(&:id)).group(:workflow_id).maximum(:created_at)

      render json: {
               workflows:
                 workflows.map do |workflow|
                   {
                     id: workflow.id,
                     name: workflow.active_version.name || workflow.name,
                     last_run_at: last_runs[workflow.id],
                   }
                 end,
             }
    end

    def create
      Workflow::DelegatedExecute.call(service_params.merge(params: { workflow_id: params[:id] })) do
        on_success { render json: success_json, status: :created }
        on_failed_policy(:can_run_workflow) { raise Discourse::NotFound }
        on_model_not_found(:workflow) { raise Discourse::NotFound }
        on_model_not_found(:published_trigger) { raise Discourse::NotFound }
        on_failure { render json: failed_json, status: :unprocessable_entity }
      end
    end
  end
end
