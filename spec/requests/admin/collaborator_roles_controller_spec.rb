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
    expect(json["roles"].sole).to include(
      "name" => "Reporting",
      "permissions" => [
        {
          "id" => "things.run",
          "scope" => "some",
          "targets" => [{ "id" => 2, "name" => "Two" }],
          "full_trust" => false,
        },
      ],
      "user_count" => 2,
    )
    expect(json["collaborators"].map { _1.dig("user", "username") }).to eq(%w[alice bob])
    expect(json["collaborators"].map { _1.dig("permissions", 0, "recent_uses") }).to eq([2, 0])
    expect(json["collaborators"].first["permissions"].sole["granted_by"]).to eq(
      [
        {
          "id" => id,
          "name" => "Reporting",
          "scope" => "some",
          "targets" => [{ "id" => 2, "name" => "Two" }],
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
