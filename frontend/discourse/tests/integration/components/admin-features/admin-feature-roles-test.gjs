import { click, fillIn, render, select } from "@ember/test-helpers";
import { module, test } from "qunit";
import AdminCollaborator from "discourse/admin/components/admin-collaborator";
import AdminFeatureCollaborators from "discourse/admin/components/admin-feature-collaborators";
import AdminFeatureRoles from "discourse/admin/components/admin-feature-roles";
import AdminRolePeople from "discourse/admin/components/admin-role-people";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";

const RUN = { id: "data_explorer.run", feature: "data_explorer" };
const BUILD = {
  id: "data_explorer.manage",
  feature: "data_explorer",
  full_trust: true,
};

const user = (id, username) => ({ id, username, avatar_template: "/a.png" });

const ANA = {
  user: user(1, "ana"),
  roles: [{ id: 1, name: "Reporting" }],
  permissions: [
    {
      id: RUN.id,
      granted_by: [
        { id: 1, name: "Reporting", targets: [{ id: 5, name: "Signups" }] },
      ],
      recent_uses: 3,
      last_used_at: "2026-12-01T10:00:00Z",
    },
  ],
  last_used_at: "2026-12-01T10:00:00Z",
};
const BEA = {
  user: user(2, "bea"),
  roles: [{ id: 2, name: "Data team" }],
  permissions: [RUN, BUILD].map(({ id }) => ({
    id,
    granted_by: [{ id: 2, name: "Data team" }],
    recent_uses: 0,
  })),
  last_used_at: "2026-12-20T10:00:00Z",
};

function stubRoles() {
  pretender.get("/admin/collaborator-roles.json", () =>
    response({
      permissions: [RUN, BUILD],
      roles: [
        {
          id: 2,
          name: "Data team",
          permissions: [{ id: BUILD.id }],
          user_count: 1,
        },
        {
          id: 1,
          name: "Reporting",
          permissions: [{ id: RUN.id, targets: [{ id: 5, name: "Signups" }] }],
          user_count: 0,
        },
      ],
      collaborators: [ANA, BEA],
    })
  );
}

const names = () =>
  [...document.querySelectorAll(".admin-list__name")].map((el) =>
    el.textContent.trim()
  );

module("Integration | Component | AdminFeatureRoles", function (hooks) {
  setupRenderingTest(hooks);
  hooks.beforeEach(stubRoles);

  test("lists roles with a tag for each permission and a count of people", async function (assert) {
    await render(<template><AdminFeatureRoles /></template>);

    assert.deepEqual(names(), ["Data team", "Reporting"]);
    assert
      .dom("[data-item-id='1'] .admin-roles-list__permission")
      .hasText("Run reports")
      .hasAttribute("href", /permission=data_explorer\.run/);
    assert
      .dom("[data-item-id='2'] .admin-roles-list__permission .d-icon")
      .exists("marks one that amounts to admin access");
    assert.dom("[data-item-id='2'] .admin-roles-list__people a").hasText("1");
    assert
      .dom("[data-item-id='1'] .admin-roles-list__people a")
      .doesNotExist("nobody to show");

    await select(".d-filter-controls__dropdown", RUN.id);
    assert.deepEqual(names(), ["Reporting"]);
  });

  test("filters people by role, by permission and by name", async function (assert) {
    await render(<template><AdminFeatureCollaborators /></template>);

    assert.deepEqual(names(), ["ana", "bea"]);
    assert.dom(".admin-collaborators__count").hasText("2 people");

    await select(".d-filter-controls__dropdown--role", "1");
    assert.deepEqual(names(), ["ana"]);

    await select(".d-filter-controls__dropdown--role", "all");
    await select(".d-filter-controls__dropdown--permission", BUILD.id);
    assert.deepEqual(names(), ["bea"]);

    await select(".d-filter-controls__dropdown--permission", RUN.id);
    assert.deepEqual(names(), ["ana", "bea"], "one that another includes");

    await fillIn(".d-filter-controls__input", "be");
    assert.deepEqual(names(), ["bea"]);
  });

  test("tags people with their roles, then their permissions", async function (assert) {
    await render(<template><AdminFeatureCollaborators /></template>);

    const role = "[data-role='1']";
    assert
      .dom(role)
      .hasText("Reporting")
      .hasAttribute("href", /role=1/);
    assert.dom(`${role} .d-icon-user`).exists();
    assert
      .dom(
        `.admin-collaborators-list__permission[data-permission='${BUILD.id}']`
      )
      .exists({ count: 1 })
      .hasText("Build reports")
      .hasAttribute("href", /permission=data_explorer\.manage/);
    assert
      .dom(".admin-collaborators-list__permission .d-icon")
      .doesNotExist("only roles have an icon");
  });

  test("sorts people by when they last used a role", async function (assert) {
    await render(<template><AdminFeatureCollaborators /></template>);

    await click("#table-header-toggle-last_used");
    assert.deepEqual(names(), ["bea", "ana"]);
    await click("#table-header-toggle-last_used");
    assert.deepEqual(names(), ["ana", "bea"]);
  });

  test("shows what each of a person's permissions comes from and its use", async function (assert) {
    await render(<template><AdminCollaborator @person={{ANA}} /></template>);

    const row = `[data-item-id='${RUN.id}']`;
    assert.dom(row).includesText("Run reports").includesText("Used 3 times");
    assert.dom(`${row} .admin-collaborator__limit`).hasText("Only Signups");
  });

  test("takes a role away from someone", async function (assert) {
    pretender.put("/admin/collaborator-roles/1/people.json", (request) => {
      assert.step(request.requestBody);
      return response({ success: "OK" });
    });
    const role = { id: 1, name: "Reporting" };
    const people = [ANA];
    this.owner.lookup("service:router").refresh = () => assert.step("refresh");

    await render(
      <template><AdminRolePeople @people={{people}} @role={{role}} /></template>
    );
    assert.dom(".admin-role-people__add-button").isDisabled();
    await click(".admin-role-people__remove");

    assert.verifySteps([JSON.stringify({ remove: ["ana"] }), "refresh"]);
  });
});
