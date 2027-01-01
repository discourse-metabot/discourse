# frozen_string_literal: true

RSpec.describe Admin::CollaboratorRolesController do
  fab!(:admin)
  fab!(:moderator)
  fab!(:alice) { Fabricate(:user, username: "alice") }
  fab!(:bob) { Fabricate(:user, username: "bob") }

  let(:plugin) { Plugin::Instance.new(nil, "/tmp/roles_plugin.rb") }
  let(:targets) do
    Module.new do
      def self.search(term) =
        [{ id: 1, name: "One" }, { id: 2, name: "Two" }].select { _1[:name].include?(term) }

      def self.named(ids) = search("").select { ids.include?(_1[:id]) }
    end
  end

  before do
    plugin.stubs(:enabled?).returns(true)
    DiscoursePluginRegistry.register_collaborator_permission(
      CollaboratorPermissions::Permission.new(id: "things.run", targets:),
      plugin,
    )
    DiscoursePluginRegistry.register_collaborator_permission(
      CollaboratorPermissions::Permission.new(
        id: "things.manage",
        full_trust: true,
        implies: ["things.run"],
      ),
      plugin,
    )
  end

  after { DiscoursePluginRegistry._raw_collaborator_permissions.reject! { _1[:plugin] == plugin } }

  def create_role(name:, permissions:)
    post "/admin/collaborator-roles.json", params: { role: { name:, permissions: } }, as: :json
  end

  def custom_roles = response.parsed_body["roles"].reject { _1["built_in"] }

  def change_people(id, **people)
    put "/admin/collaborator-roles/#{id}/people.json", params: people, as: :json
  end

  it "is for admins only, whatever their roles" do
    role = CollaboratorRole.create!(name: "Everything")
    role.permissions.create!(permission: "things.manage")
    role.assignments.create!(user: moderator)
    role.assignments.create!(user: alice)

    [moderator, alice].each do |user|
      sign_in(user)
      get "/admin/collaborator-roles.json"
      expect(response.status).to eq(404)
      create_role(name: "Mine", permissions: [])
      expect(response.status).to eq(404)
      change_people(role.id, add: [user.username])
      expect(response.status).to eq(404)
    end
  end

  it "creates, lists, updates and deletes a role" do
    sign_in(admin)
    create_role(name: "Reporting", permissions: [{ id: "things.run", target_ids: [2] }])
    expect(response.status).to eq(200), response.body
    id = response.parsed_body.dig("role", "id")
    change_people(id, add: %w[alice Bob])
    expect(response.status).to eq(200), response.body
    CollaboratorPermissionUse.log(alice, "things.run")
    CollaboratorPermissionUse.log(alice, "things.run")

    get "/admin/collaborator-roles.json"
    json = response.parsed_body
    expect(custom_roles.sole).to include(
      "name" => "Reporting",
      "permissions" => [
        {
          "id" => "things.run",
          "scope" => "some",
          "targets" => [{ "id" => 2, "name" => "Two" }],
          "denied" => nil,
          "full_trust" => false,
        },
      ],
      "user_count" => 2,
    )
    people = json["collaborators"].reject { _1["built_in"] }
    expect(people.map { _1.dig("user", "username") }).to eq(%w[alice bob])
    expect(people.map { _1.dig("permissions", 0, "recent_uses") }).to eq([2, 0])
    expect(people.first["permissions"].sole["granted_by"]).to eq(
      [
        {
          "kind" => "role",
          "id" => id,
          "name" => "Reporting",
          "via" => nil,
          "scope" => "some",
          "targets" => [{ "id" => 2, "name" => "Two" }],
          "denied" => nil,
        },
      ],
    )

    put "/admin/collaborator-roles/#{id}.json",
        params: {
          role: {
            name: "Reports",
            permissions: [{ id: "things.manage" }],
          },
        },
        as: :json
    expect(response.status).to eq(200)
    change_people(id, remove: ["alice"])
    expect(response.status).to eq(200)
    expect(Guardian.new(alice.reload).has_collaborator_permission?("things.run")).to eq(false)
    expect(Guardian.new(bob).has_collaborator_permission?("things.run")).to eq(true)

    delete "/admin/collaborator-roles/#{id}.json"
    expect(response.status).to eq(200)
    expect(User.find(bob.id).collaborator_grants.ids).to be_empty
    expect(
      UserHistory.where(acting_user: admin).where("custom_type LIKE '%collaborator_role'").count,
    ).to eq(5)
  end

  it "lists Admin and Moderator, with what moderators' settings add" do
    SiteSetting.moderators_view_emails = true
    SiteSetting.moderators_manage_groups = false
    sign_in(admin)
    get "/admin/collaborator-roles.json"
    roles = response.parsed_body["roles"]
    expect(roles.map { _1["id"] }).to eq(%w[admin moderator])
    expect(roles.last["permissions"].map { _1["id"] }).to include("moderators.view_emails").and(
      exclude("moderators.manage_groups"),
    )
    expect(roles.last["user_count"]).to eq(1)
    get "/admin/collaborator-roles/moderator/assignments.json"
    expect(response.parsed_body["assignments"].map { _1.dig("user", "username") }).to include(
      moderator.username,
    )
  end

  it "gives a role to groups and bots, until a date" do
    bot = Fabricate(:user, id: -4242, username: "helper_bot")
    group = Fabricate(:group, name: "data_team", users: [bob])
    open_group = Fabricate(:group, name: "anyone", public_admission: true, users: [alice])
    role = CollaboratorRole.create!(name: "Reporting")
    role.permissions.create!(permission: "things.run")
    can = ->(user) { User.find(user.id).guardian.has_collaborator_permission?("things.run") }
    sign_in(admin)

    get "/admin/collaborator-roles/assignees.json", params: { term: "data" }
    expect(response.parsed_body["assignees"].map { _1["kind"] }).to eq(["group"])
    get "/admin/collaborator-roles/assignees.json", params: { term: "anyone" }
    expect(response.parsed_body["assignees"]).to be_empty

    change_people(role.id, add: %w[anyone])
    expect(response.status).to eq(422)
    change_people(role.id, add: %w[admins])
    expect(response.status).to eq(422)
    change_people(role.id, add: %w[helper_bot data_team], timeframe: "week")
    expect(response.status).to eq(200), response.body
    expect([bot, bob, alice].map(&can)).to eq([true, true, false])

    get "/admin/collaborator-roles/#{role.id}/assignments.json"
    expect(response.parsed_body["assignments"].map { _1["expires_at"] }).to all(be_present)
    get "/admin/collaborator-roles.json"
    expect(custom_roles.sole["user_count"]).to eq(2)

    # Opened up since.
    group.update!(public_admission: true)
    expect(can.(bob)).to eq(false)
    group.update!(public_admission: false)
    group.remove(bob)
    expect(can.(bob)).to eq(false)
    group.add(bob)

    freeze_time(8.days.from_now)
    expect([bot, bob].map(&can)).to eq([false, false])
    Jobs::ExpireCollaboratorRoles.new.execute({})
    expect(role.assignments.count).to eq(0)
    expect(
      UserHistory.where(
        acting_user: Discourse.system_user,
        custom_type: "update_collaborator_role",
      ).count,
    ).to eq(1)
  end

  it "shows everything someone can do, where it's from, and what acts for them" do
    DiscoursePluginRegistry.register_collaborator_permission(
      CollaboratorPermissions::Permission.new(
        id: "things.post",
        group_setting: :create_topic_allowed_groups,
        api_key_scopes: %w[topics:write],
        mcp_scopes: %w[mcp:content:write],
      ),
      plugin,
    )
    group = Fabricate(:group, name: "data_team", users: [alice])
    SiteSetting.create_topic_allowed_groups = group.id.to_s
    role = CollaboratorRole.create!(name: "Reporting")
    role.permissions.create!(permission: "things.run", target_ids: [1])
    role.assignments.create!(group:, assigned_by: admin)
    key = ApiKey.new(user: alice, created_by: admin, description: "Sync", scope_mode: "granular")
    key.api_key_scopes.build(resource: "topics", action: "write")
    key.api_key_scopes.build(resource: "topics", action: "read")
    key.save!
    ApiKey.create!(created_by: admin, description: "Migration", scope_mode: "global")
    sign_in(admin)

    get "/admin/collaborator-roles/people/alice.json"
    person = response.parsed_body["person"]
    expect(person["assignments"].sole).to include(
      "group" => {
        "id" => group.id,
        "name" => "data_team",
      },
      "assigned_by" => admin.username,
    )
    by_id = person["permissions"].index_by { _1["id"] }
    expect(by_id.keys).to contain_exactly("things.run", "things.post")
    expect(by_id["things.run"]["granted_by"].sole).to include(
      "kind" => "role",
      "via" => "data_team",
    )
    expect(by_id["things.post"]["granted_by"].sole).to include(
      "kind" => "group",
      "name" => "data_team",
      "setting" => "create_topic_allowed_groups",
    )
    expect(person["keys"]).to contain_exactly(
      include(
        "kind" => "api_key",
        "name" => "Sync",
        "permissions" => [{ "id" => "things.post", "usable" => true }],
        "other_scopes" => ["topics:read"],
      ),
      include("kind" => "shared_api_key", "name" => "Migration", "access" => "global"),
    )

    # Someone with no role, whose key has a scope that gives them nothing.
    key.update!(user: bob)
    get "/admin/collaborator-roles/people/bob.json"
    person = response.parsed_body["person"]
    expect(person["permissions"]).to be_empty
    expect(person["keys"].find { _1["name"] == "Sync" }["permissions"]).to eq(
      [{ "id" => "things.post", "usable" => false }],
    )

    get "/admin/collaborator-roles/people/#{admin.username}.json"
    person = response.parsed_body["person"]
    expect(person["built_in"]).to eq("admin")
    expect(person["permissions"].map { _1.dig("granted_by", 0, "id") }.uniq).to eq(["admin"])

    sign_in(moderator)
    get "/admin/collaborator-roles/people/alice.json"
    expect(response.status).to eq(404)
  end

  it "refuses permissions and people it doesn't know" do
    sign_in(admin)
    create_role(name: "Nope", permissions: [{ id: "site.everything" }])
    expect(response.status).to eq(400)
    expect(CollaboratorRole.count).to eq(0)

    role = CollaboratorRole.create!(name: "Reporting")
    change_people(role.id, add: %w[alice nobody_here])
    expect(response.status).to eq(422)
    expect(role.users).to be_empty
  end

  it "adds up roles, and grants nothing once the targets or the plugin are gone" do
    first = CollaboratorRole.create!(name: "First")
    first.permissions.create!(permission: "things.run", target_ids: [1])
    second = CollaboratorRole.create!(name: "Second")
    second.permissions.create!(permission: "things.run", target_ids: [])
    [first, second].each { _1.assignments.create!(user: alice) }

    grants = CollaboratorPermissions::Grants.new(alice)
    expect(grants.target_ids("things.run")).to eq([1])
    expect(grants.allow?("things.run", OpenStruct.new(id: 1))).to eq(true)
    expect(grants.allow?("things.run", OpenStruct.new(id: 2))).to eq(false)

    first.permissions.first.update!(target_ids: [])
    expect(CollaboratorPermissions::Grants.new(alice).allow?("things.run")).to eq(false)

    first.permissions.first.update!(target_ids: nil)
    plugin.stubs(:enabled?).returns(false)
    expect(CollaboratorPermissions::Grants.new(alice).ids).to be_empty
  end
end
