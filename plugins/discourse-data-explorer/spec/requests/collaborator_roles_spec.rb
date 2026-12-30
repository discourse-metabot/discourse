# frozen_string_literal: true

RSpec.describe "Data Explorer through a role" do
  fab!(:user)
  fab!(:shared) { Fabricate(:query, name: "Shared", sql: "SELECT 1 AS one") }
  fab!(:other) { Fabricate(:query, name: "Other", sql: "SELECT 2 AS two") }

  let(:api_headers) { { "HTTP_API_VERSION" => JsonApiKit::Timeline.current.to_s } }
  let(:base) { "/admin/plugins/discourse-data-explorer" }

  before do
    SiteSetting.data_explorer_enabled = true
    sign_in(user)
  end

  def grant(permission, target_ids: nil)
    role = CollaboratorRole.create!(name: permission)
    role.permissions.create!(permission:, target_ids:)
    role.assignments.create!(user:)
  end

  it "changes nothing for someone without a role" do
    get "#{base}/queries.json"
    expect(response.status).to eq(403)
    Fabricate(:query_group, query: shared, group: Fabricate(:group, users: [user]))
    get "#{base}/queries/#{shared.id}.json"
    expect(response.status).to eq(403)
    post "#{base}/queries/#{shared.id}/run.json"
    expect(response.status).to eq(403)
    get "/admin"
    expect(response.status).to eq(404)
  end

  it "runs only the selected reports, without showing their SQL" do
    grant("data_explorer.run", target_ids: [shared.id])

    get "#{base}/queries.json"
    expect(response.parsed_body["queries"].pluck("name")).to eq(["Shared"])
    get "/api/data-explorer/queries", headers: api_headers
    expect(JSON.parse(response.body)["data"].map { _1.dig("attributes", "name") }).to eq(["Shared"])
    expect(response.body).not_to include("SELECT 1")
    get "/api/data-explorer/queries/#{other.id}", headers: api_headers
    expect(response.status).to eq(404)
    get "#{base}/queries/#{shared.id}.json"
    expect(response.parsed_body["query"]).to include("name" => "Shared").and(exclude("sql"))
    post "#{base}/queries/#{shared.id}/run.json", params: { explain: "true" }, xhr: true
    expect(response.parsed_body["rows"]).to eq([[1]])
    expect(response.parsed_body["explain"]).to be_blank
    expect(CollaboratorPermissionUse.where(user:).pluck(:permission, :uses)).to eq(
      [["data_explorer.run", 1]],
    )

    get "#{base}/queries/#{other.id}.json"
    expect(response.status).to eq(404)
    post "#{base}/queries/#{other.id}/run.json", xhr: true
    expect(response.status).to eq(404)
    post "#{base}/queries/preview.json", params: { sql: "SELECT 1" }
    expect(response.status).to eq(403)
    put "#{base}/queries/#{shared.id}.json", params: { query: { name: "Mine" } }
    expect(response.status).to eq(403)
    get "#{base}/queries/#{shared.id}.json", params: { export: true }
    expect(response.status).to eq(403)
  end

  it "builds reports, whose SQL can read stored secrets" do
    grant("data_explorer.manage")
    DB.exec(<<~SQL)
      INSERT INTO site_settings (name, data_type, value, created_at, updated_at)
      VALUES ('discourse_connect_secret', 1, 'a-very-secret-secret', NOW(), NOW())
    SQL

    post "#{base}/queries.json", params: { query: { name: "New", sql: "SELECT 1" } }
    expect(response.status).to eq(200)

    # Why this permission is marked `full_trust`.
    post "#{base}/queries/preview.json",
         params: {
           sql: "SELECT value FROM site_settings WHERE name = 'discourse_connect_secret'",
         }
    expect(response.parsed_body["rows"]).to eq([["a-very-secret-secret"]])
  end

  it "opens the admin with only its own pages" do
    grant("data_explorer.run", target_ids: [shared.id])

    get "/admin"
    expect(response.status).to eq(200)
    get "/admin/features/registry.json"
    features = response.parsed_body["adminIa"]["features"]
    expect(features.map { _1.dig("item", "id") }).to eq(["data-explorer"])
    expect(features.sole["tabs"].pluck("id")).to eq(["queries"])
    get "/admin/plugins.json"
    expect(response.parsed_body["plugins"].pluck("name")).to eq(["discourse-data-explorer"])
    get "/admin/plugins/discourse-data-explorer.json"
    expect(response.status).to eq(200)

    %w[
      /admin/plugins/discourse-solved.json
      /admin/users/list/active.json
      /admin/site_settings.json
      /admin/logs/staff_action_logs.json
      /admin/dashboard.json
      /admin/features/favorites.json
    ].each do |path|
      get path
      expect(response.status).to eq(404), "#{path} gave #{response.status}"
    end
  end

  it "adds a moderator's delegated pages to the ones moderators have" do
    user.update!(moderator: true)
    grant("data_explorer.run")

    get "/admin/features/registry.json"
    features = response.parsed_body["adminIa"]["features"].map { _1.dig("item", "id") }
    expect(features).to include("data-explorer", "users")
    get "/admin/plugins/discourse-data-explorer/queries.json"
    expect(response.status).to eq(200)
    get "/admin/collaborator-roles.json"
    expect(response.status).to eq(404)
  end

  it "keeps the admin closed when none of someone's roles have pages there" do
    grant("events.create")

    get "/admin"
    expect(response.status).to eq(404)
  end
end
