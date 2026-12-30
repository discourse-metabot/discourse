import Component from "@glimmer/component";
import { cached } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import AdminConfigAreaCard from "discourse/admin/components/admin-config-area-card";
import {
  permissionDescription,
  permissionLabel,
} from "discourse/admin/lib/collaborator-roles";
import BackButton from "discourse/components/back-button";
import Form from "discourse/components/form";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import EmailGroupUserChooser from "discourse/select-kit/components/email-group-user-chooser";
import DButton from "discourse/ui-kit/d-button";
import DMultiSelect from "discourse/ui-kit/d-multi-select";
import { i18n } from "discourse-i18n";

// FormKit reads dots in a field's name as a path.
const key = (id, suffix = "") => `${id.replace(".", "__")}${suffix}`;
const value = (data, id, suffix) => data[key(id, suffix)];

// Spike: a role: what it lets people do, limited to some records when the
// permission can be, and who has it.
export default class AdminRoleForm extends Component {
  @service dialog;
  @service router;
  @service toasts;

  @cached
  get formData() {
    const { role, permissions } = this.args;
    const data = {
      name: role?.name ?? "",
      description: role?.description ?? "",
      usernames: role?.users.map((user) => user.username) ?? [],
    };
    for (const { id } of permissions) {
      const held = role?.permissions.find((permission) => permission.id === id);
      data[key(id)] = Boolean(held);
      data[key(id, "_scope")] = held?.targets ? "some" : "all";
      data[key(id, "_targets")] = held?.targets ?? [];
    }
    return data;
  }

  get features() {
    const features = Map.groupBy(this.args.permissions, (p) => p.feature);
    return [...features].map(([id, permissions]) => ({
      name: i18n(`admin.roles.features.${id}`),
      permissions,
    }));
  }

  @action
  loadTargets(permission, term) {
    return ajax("/admin/collaborator-roles/targets.json", {
      data: { permission, term },
    }).then(({ targets }) => targets);
  }

  @action
  async save(data) {
    const { role, permissions } = this.args;
    const payload = {
      name: data.name,
      description: data.description,
      usernames: data.usernames,
      permissions: permissions
        .filter(({ id }) => value(data, id))
        .map(({ id, scopable }) => ({
          id,
          target_ids:
            scopable && value(data, id, "_scope") === "some"
              ? value(data, id, "_targets").map((target) => target.id)
              : null,
        })),
    };
    try {
      await ajax(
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
      this.router.transitionTo("adminFeatures.item.tab", "roles", "roles");
    } catch (error) {
      popupAjaxError(error);
    }
  }

  @action
  destroy() {
    const { role } = this.args;
    this.dialog.deleteConfirm({
      message: i18n("admin.roles.delete_confirm", { name: role.name }),
      didConfirm: async () => {
        try {
          await ajax(`/admin/collaborator-roles/${role.id}.json`, {
            type: "DELETE",
          });
          this.router.transitionTo("adminFeatures.item.tab", "roles", "roles");
        } catch (error) {
          popupAjaxError(error);
        }
      },
    });
  }

  <template>
    <BackButton
      @label="admin.roles.back"
      @models={{array "roles" "roles"}}
      @route="adminFeatures.item.tab"
    />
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
        {{#each this.features as |feature|}}
          <AdminConfigAreaCard
            class="admin-role-form__feature"
            @translatedHeading={{feature.name}}
          >
            <:content>
              {{#each feature.permissions as |permission|}}
                <form.Field
                  @format="full"
                  @name={{key permission.id}}
                  @title={{permissionLabel permission.id}}
                  @type="checkbox"
                  as |field|
                >
                  <field.Control>{{permissionDescription
                      permission.id
                    }}</field.Control>
                </form.Field>
                {{#if (value data permission.id)}}
                  {{#if permission.full_trust}}
                    <form.Alert @icon="triangle-exclamation" @type="warning">
                      {{i18n "admin.roles.form.full_trust"}}
                    </form.Alert>
                  {{/if}}
                  {{#if permission.scopable}}
                    <div class="admin-role-form__scope">
                      <form.Field
                        @format="full"
                        @name={{key permission.id "_scope"}}
                        @title={{i18n "admin.roles.form.scope"}}
                        @type="radio-group"
                        as |field|
                      >
                        <field.Control as |group|>
                          <group.Radio @value="all">{{i18n
                              "admin.roles.form.all"
                            }}</group.Radio>
                          <group.Radio @value="some">{{i18n
                              "admin.roles.form.some"
                            }}</group.Radio>
                        </field.Control>
                      </form.Field>
                      {{#if (eq (value data permission.id "_scope") "some")}}
                        <form.Field
                          @format="full"
                          @name={{key permission.id "_targets"}}
                          @showTitle={{false}}
                          @title={{i18n "admin.roles.form.some"}}
                          @type="custom"
                          @validation="required"
                          as |field|
                        >
                          <field.Control>
                            <DMultiSelect
                              @label={{i18n "admin.roles.form.choose"}}
                              @loadFn={{fn this.loadTargets permission.id}}
                              @onChange={{field.set}}
                              @selection={{field.value}}
                            >
                              <:selection
                                as |target|
                              >{{target.name}}</:selection>
                              <:result as |target|>{{target.name}}</:result>
                            </DMultiSelect>
                          </field.Control>
                        </form.Field>
                      {{/if}}
                    </div>
                  {{/if}}
                {{/if}}
              {{/each}}
            </:content>
          </AdminConfigAreaCard>
        {{/each}}
      </form.Section>

      <form.Field
        @description={{i18n "admin.roles.form.people_description"}}
        @format="large"
        @name="usernames"
        @title={{i18n "admin.roles.form.people"}}
        @type="custom"
        as |field|
      >
        <field.Control>
          <EmailGroupUserChooser
            @onChange={{field.set}}
            @options={{hash
              filterPlaceholder="admin.roles.form.people_placeholder"
              includeGroups=false
              maximum=500
            }}
            @value={{field.value}}
          />
        </field.Control>
      </form.Field>

      <form.Actions>
        <form.Submit @label="admin.roles.save" />
        {{#if @role}}
          <DButton
            class="btn-danger admin-role-form__delete"
            @action={{this.destroy}}
            @icon="trash-can"
            @label="admin.roles.delete"
          />
        {{/if}}
      </form.Actions>
    </Form>
  </template>
}
