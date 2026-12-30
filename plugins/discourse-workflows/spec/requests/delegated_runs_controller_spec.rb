# frozen_string_literal: true

RSpec.describe DiscourseWorkflows::DelegatedRunsController do
  fab!(:user)

  def workflow(name, published: true, type: "trigger:manual")
    Fabricate(
      :discourse_workflows_workflow,
      name:,
      published:,
      nodes: [
        {
          "id" => "t-#{name}",
          "type" => type,
          "typeVersion" => "1.0",
          "name" => "Start",
          "parameters" => {
          },
        },
      ],
      connections: {
      },
    )
  end

  let!(:mine) { workflow("Mine") }
  let!(:other) { workflow("Other") }
  let!(:draft) { workflow("Draft", published: false) }

  before do
    SiteSetting.enable_discourse_workflows = true
    sign_in(user)
  end

  def grant(target_ids)
    role = CollaboratorRole.create!(name: "Runner")
    role.permissions.create!(permission: "workflows.run", target_ids:)
    role.assignments.create!(user:)
  end

  it "isn't there without a role" do
    get "/admin/plugins/discourse-workflows/run.json"
    expect(response.status).to eq(404)
  end

  it "lists and runs only the selected, published workflows" do
    grant([mine.id, draft.id])

    get "/admin/plugins/discourse-workflows/run.json"
    expect(response.parsed_body["workflows"].pluck("name")).to eq(["Mine"])

    expect_enqueued_with(
      job: Jobs::DiscourseWorkflows::ExecuteWorkflow,
      args: {
        workflow_id: mine.id,
        workflow_version_id: mine.reload.active_version_id,
        user_id: user.id,
      },
    ) { post "/admin/plugins/discourse-workflows/run/#{mine.id}.json" }
    expect(response.status).to eq(201)
    expect(CollaboratorPermissionUse.where(user:).pluck(:permission)).to eq(["workflows.run"])

    [other, draft].each do |workflow|
      post "/admin/plugins/discourse-workflows/run/#{workflow.id}.json"
      expect(response.status).to eq(404)
    end
    get "/admin/plugins/discourse-workflows/workflows.json"
    expect(response.status).to eq(404)
    get "/admin/plugins/discourse-workflows/credentials.json"
    expect(response.status).to eq(404)
  end
end
