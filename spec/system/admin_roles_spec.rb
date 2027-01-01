# frozen_string_literal: true

describe "Admin | Roles" do
  fab!(:admin) { Fabricate(:admin, username: "jane_admin") }
  fab!(:analyst) { Fabricate(:user, username: "ana_analyst", name: "Ana Example") }
  fab!(:organizer) { Fabricate(:user, username: "olly_organizer") }
  fab!(:builder) { Fabricate(:user, username: "bea_builder") }

  let(:toasts) { PageObjects::Components::Toasts.new }

  before do
    SiteSetting.data_explorer_enabled = true
    SiteSetting.enable_discourse_workflows = true
    SiteSetting.discourse_events_enabled = true
    [
      ["Monthly active members", "Members who read or posted each month", "SELECT 42 AS members"],
      ["Unanswered questions", "Topics without a reply after two days", "SELECT 7 AS topics"],
      ["Members by email domain", "Where members work", "SELECT 1 AS n"],
    ].each { |name, description, sql| Fabricate(:query, name:, description:, sql:, user: admin) }
    ["Send the weekly digest", "Archive old event topics"].each do |name|
      Fabricate(
        :discourse_workflows_workflow,
        name:,
        published: true,
        nodes: [
          {
            "id" => "t-#{name.parameterize}",
            "type" => "trigger:manual",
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
  end

  it "lets an admin delegate reports to someone, who sees only those" do
    sign_in(admin)
    visit("/admin/features/roles/roles")
    expect(page).to have_css(".admin-roles-list__row", count: 2)

    click_button(I18n.t("admin_js.admin.roles.add"))
    form = PageObjects::Components::FormKit.new(".admin-role-form")
    form.field("name").fill_in("Reporting")
    form.field("description").fill_in("The analytics team's monthly numbers")
    form.field("data_explorer__run").toggle
    form.field("data_explorer__run_scope").select("some")
    find(".admin-role-permissions__scope .d-multi-select-trigger").click
    find(".d-multi-select-content .d-multi-select__result", text: "Monthly active members").click
    find(".d-multi-select-content .d-multi-select__result", text: "Unanswered questions").click
    send_keys(:escape)
    form.submit
    find(".admin-role-people__picker").click
    find(".d-multi-select-content input").fill_in(with: "ana_analyst")
    find(".d-multi-select-content .d-multi-select__result", text: "ana_analyst").click
    send_keys(:escape)
    find(".admin-role-people__add-button").click
    expect(page).to have_css(".admin-role-people__row", text: "ana_analyst")

    builders =
      CollaboratorRole.create!(
        name: "Data team",
        description: "Builds the reports everyone else runs",
      )
    builders.permissions.create!(permission: "data_explorer.manage")
    builders.assignments.create!(user: builder)
    events =
      CollaboratorRole.create!(name: "Events", description: "Plans meetups and runs the digest")
    events.permissions.create!(permission: "events.create")
    events.permissions.create!(
      permission: "workflows.run",
      target_ids: [DiscourseWorkflows::Workflow.find_by(name: "Send the weekly digest").id],
    )
    [organizer, analyst].each { events.assignments.create!(user: _1) }
    6.times { CollaboratorPermissionUse.log(builder, "data_explorer.manage") }

    sign_in(analyst)
    visit("/admin")
    expect(page).to have_css(".admin-collaborator-home .admin-feature-card", count: 2)
    visit("/admin/features/data-explorer/queries")
    expect(page).to have_css(".query-row", count: 2)
    expect(page).to have_no_css(".query-row__menu-trigger")
    find(".query-row", text: "Monthly active members").find(".query-row__edit").click
    expect(page).to have_no_css(".query-editor")
    find(
      ".query-run-split-button button, .query-action-bar__left .btn-primary",
      match: :first,
    ).click
    expect(page).to have_css(".query-results", text: "42")
    visit("/admin/features/workflows/run")
    expect(page).to have_css(".workflows-delegated-runs", text: "Send the weekly digest")
    expect(page).to have_no_text("Archive old event topics")
    click_button("Run")
    expect(toasts).to have_success("“Send the weekly digest” started")

    sign_in(admin)
    visit("/admin/features/roles/roles")
    expect(page).to have_css(".admin-roles-list__row", count: 5)
    find(".admin-roles-list__permission", text: "Run reports").click
    expect(page).to have_css(".admin-roles-list__row", count: 1)
    find(".admin-roles-list__row", text: "Reporting").find(".admin-roles-list__people a").click
    expect(page).to have_css(".admin-collaborators-list__row", count: 1)
    click_link("ana_analyst")
    expect(page).to have_css(
      ".admin-collaborator__permission",
      text: /Run reports.*Only Monthly active members, Unanswered questions.*Used once/m,
    )
    visit("/admin/features/roles/roles/#{builders.id}")
    expect(page).to have_css(".admin-role-permissions__hint", text: "All but the ones with secrets")
    expect(page).to have_no_css(".admin-role-permissions__warning")
    find(".admin-role-permissions__scope .form-kit__container", text: "Also allow").find(
      ".d-multi-select-trigger",
    ).click
    find(".d-multi-select-content .d-multi-select__result", text: "user_emails").click
    send_keys(:escape)
    expect(page).to have_css(".admin-role-permissions__warning", text: "user_emails")
    find(".admin-role-permissions__scope .form-kit__container", text: "Don't allow").find(
      ".d-multi-select-trigger",
    ).click
    find(".d-multi-select-content input").fill_in(with: "badges")
    find(".d-multi-select-content .d-multi-select__result", text: "badges", match: :first).click
    send_keys(:escape)
    form = PageObjects::Components::FormKit.new(".admin-role-form")
    form.submit
    expect(toasts).to have_success("Role saved")
    expect(
      CollaboratorRolePermission.find_by(permission: "data_explorer.manage"),
    ).to have_attributes(scope: "standard", target_names: ["user_emails"], denied_names: [/badges/])
    form.field("data_explorer__manage_scope").select("all")
    expect(page).to have_css(".admin-role-permissions__warning", text: "as admins")
  end
end
