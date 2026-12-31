import Component from "@glimmer/component";
import { cached } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import {
  permissionDescription,
  permissionLabel,
  permissionsByFeature,
} from "discourse/admin/lib/collaborator-roles";
import Form from "discourse/components/form";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DMultiSelect from "discourse/ui-kit/d-multi-select";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import DSelect from "discourse/ui-kit/select/d-select";
import I18n, { i18n } from "discourse-i18n";

// FormKit reads dots in a field's name as a path.
const key = (id, suffix = "") => `${id.replace(".", "__")}${suffix}`;
const value = (data, id, suffix) => data[key(id, suffix)];
const ids = (records) => records.map(({ id }) => id);

// A permission's own words for its limits, or those they share.
const scopeText = (permission, name) =>
  i18n(
    [
      `admin.roles.permissions.${permission}.scopes.${name}`,
      `admin.roles.form.${name}`,
    ].find((text) => I18n.lookup(text)) ?? `admin.roles.form.${name}`
  );
const scopeHint = (permission, scope) => {
  const text = `admin.roles.permissions.${permission}.scopes.${scope}_hint`;
  return I18n.lookup(text) && i18n(text);
};

const chooseText = (scope) =>
  i18n(`admin.roles.form.${scope === "some" ? "choose" : "choose_more"}`);

// Why someone with this has to be trusted like an admin, if so.
const warning = (permission, data) => {
  const scope = value(data, permission.id, "_scope");
  if (
    permission.full_trust ||
    (permission.scopes?.length > 2 && scope === "all")
  ) {
    return i18n("admin.roles.form.full_trust");
  }
  const sensitive = (
    scope === "all" ? [] : value(data, permission.id, "_targets")
  ).filter((target) => target.sensitive);
  return (
    sensitive.length &&
    i18n("admin.roles.form.sensitive", {
      names: sensitive.map(({ name }) => name).join(", "),
    })
  );
};

// Spike: a role's name and what it lets people do, each permission a row,
// limited to some records when it can be. Who has it is on its own page
// (AdminRolePeople), where a new role goes next.
export default class AdminRoleForm extends Component {
  @service router;
  @service siteSettings;
  @service toasts;

  @cached
  get formData() {
    const { role, permissions } = this.args;
    const data = {
      name: role?.name ?? "",
      description: role?.description ?? "",
    };
    for (const { id, scopes } of permissions) {
      const held = role?.permissions.find((permission) => permission.id === id);
      data[key(id)] = Boolean(held);
      data[key(id, "_scope")] = held?.scope ?? scopes?.[0];
      data[key(id, "_targets")] = held?.targets ?? [];
    }
    return data;
  }

  get features() {
    return permissionsByFeature(this.args.permissions);
  }

  @action
  scopeOptions({ id: permission, scopes }) {
    return scopes.map((id) => ({ id, name: scopeText(permission, id) }));
  }

  @action
  loadTargets(permission, scope, term) {
    return ajax("/admin/collaborator-roles/targets.json", {
      data: { permission, scope, term },
    }).then(({ targets }) => targets);
  }

  @action
  async loadTargetOptions(permission, scope, term) {
    return { options: await this.loadTargets(permission, scope, term) };
  }

  // The form holds records, for the names; the select gives ids first.
  @action
  setTargets(field, _ids, records) {
    field.set(records);
  }

  @action
  async save(data) {
    const { role, permissions } = this.args;
    const payload = {
      name: data.name,
      description: data.description,
      permissions: permissions
        .filter(({ id }) => value(data, id))
        .map(({ id, scopable }) => {
          const scope = scopable ? value(data, id, "_scope") : null;
          return {
            id,
            scope,
            target_ids:
              scope && scope !== "all"
                ? ids(value(data, id, "_targets"))
                : null,
          };
        }),
    };
    try {
      const { role: saved } = await ajax(
        role
          ? `/admin/collaborator-roles/${role.id}.json`
          : "/admin/collaborator-roles.json",
        {
          type: role ? "PUT" : "POST",
          contentType: "application/json",
          data: JSON.stringify({ role: payload }),
        }
      );
      this.toasts.success({
        duration: "short",
        data: { message: i18n("admin.roles.saved") },
      });
      role
        ? this.router.refresh("adminRole")
        : this.router.transitionTo("adminRole.people", saved.id);
    } catch (error) {
      popupAjaxError(error);
    }
  }

  <template>
    <Form
      class="admin-role-form"
      @data={{this.formData}}
      @onSubmit={{this.save}}
      as |form data|
    >
      <form.Field
        @format="large"
        @name="name"
        @title={{i18n "admin.roles.form.name"}}
        @type="input"
        @validation="required|length:1,100"
        as |field|
      >
        <field.Control
          placeholder={{i18n "admin.roles.form.name_placeholder"}}
        />
      </form.Field>
      <form.Field
        @format="large"
        @name="description"
        @title={{i18n "admin.roles.form.description"}}
        @type="input"
        @validation="length:0,500"
        as |field|
      >
        <field.Control />
      </form.Field>

      <form.Section @title={{i18n "admin.roles.form.permissions"}}>
        <div class="admin-role-permissions">
          {{#each this.features as |feature|}}
            <h4 class="admin-role-permissions__feature">{{feature.name}}</h4>
            {{#each feature.permissions as |permission|}}
              <div
                class="admin-role-permissions__row"
                data-permission={{permission.id}}
              >
                <form.Field
                  @format="full"
                  @name={{key permission.id}}
                  @title={{permissionLabel permission.id}}
                  @type="checkbox"
                  as |field|
                >
                  <field.Control
                    aria-describedby={{key permission.id "_description"}}
                  />
                </form.Field>
                <div
                  class="admin-role-permissions__description"
                  id={{key permission.id "_description"}}
                >
                  {{permissionDescription permission.id}}
                  {{#if (value data permission.id)}}
                    {{#let (warning permission data) as |text|}}
                      {{#if text}}
                        <div
                          class="admin-role-permissions__warning"
                          role="alert"
                        >
                          {{dIcon "triangle-exclamation"}}
                          {{text}}
                        </div>
                      {{/if}}
                    {{/let}}
                  {{/if}}
                </div>
                {{#if (and permission.scopable (value data permission.id))}}
                  <div class="admin-role-permissions__scope">
                    <form.Field
                      @format="full"
                      @name={{key permission.id "_scope"}}
                      @showTitle={{false}}
                      @title={{i18n "admin.roles.form.scope"}}
                      @type="select"
                      @validation="required"
                      as |field|
                    >
                      <field.Control
                        @includeNone={{false}}
                        @options={{this.scopeOptions permission}}
                        @variant="static"
                      />
                    </form.Field>
                    {{#let (value data permission.id "_scope") as |scope|}}
                      {{#let (scopeHint permission.id scope) as |hint|}}
                        {{#if hint}}
                          <div
                            class="admin-role-permissions__hint"
                          >{{hint}}</div>
                        {{/if}}
                      {{/let}}
                      {{#unless (eq scope "all")}}
                        <form.Field
                          @format="full"
                          @name={{key permission.id "_targets"}}
                          @showTitle={{false}}
                          @title={{i18n "admin.roles.form.some"}}
                          @type="custom"
                          @validation={{if (eq scope "some") "required"}}
                          as |field|
                        >
                          <field.Control>
                            {{! TODO (select-kit-replacement-cleanup): Remove the legacy branch after rollout. }}
                            {{#if this.siteSettings.enable_new_select_controls}}
                              <DSelect
                                @load={{fn
                                  this.loadTargetOptions
                                  permission.id
                                  scope
                                }}
                                @multiple={{true}}
                                @onChange={{fn this.setTargets field}}
                                @texts={{hash
                                  ariaLabel=(i18n "admin.roles.form.some")
                                  placeholder=(chooseText scope)
                                }}
                                @value={{ids field.value}}
                                @valueRecords={{field.value}}
                              />
                            {{else}}
                              <DMultiSelect
                                @label={{chooseText scope}}
                                @loadFn={{fn
                                  this.loadTargets
                                  permission.id
                                  scope
                                }}
                                @onChange={{field.set}}
                                @selection={{field.value}}
                              >
                                <:selection
                                  as |target|
                                >{{target.name}}</:selection>
                                <:result as |target|>{{target.name}}</:result>
                              </DMultiSelect>
                            {{/if}}
                          </field.Control>
                        </form.Field>
                      {{/unless}}
                    {{/let}}
                  </div>
                {{/if}}
              </div>
            {{/each}}
          {{/each}}
        </div>
      </form.Section>

      <form.Actions>
        <form.Submit
          @label={{if @role "admin.roles.save" "admin.roles.create"}}
        />
      </form.Actions>
    </Form>
  </template>
}
