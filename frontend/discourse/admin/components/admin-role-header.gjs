import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import AdminNav from "discourse/admin/components/admin-nav";
import BackButton from "discourse/components/back-button";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DNavItem from "discourse/ui-kit/d-nav-item";
import DPageSubheader from "discourse/ui-kit/d-page-subheader";
import { i18n } from "discourse-i18n";

// Spike: the top of a role's pages: what it lets people do, and who has it.
export default class AdminRoleHeader extends Component {
  @service dialog;
  @service router;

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
    <DPageSubheader @titleLabel={{@role.name}}>
      <:actions as |actions|>
        {{#unless @role.built_in}}
          <actions.Danger
            class="admin-role__delete"
            @action={{this.destroy}}
            @icon="trash-can"
            @label="admin.roles.delete"
          />
        {{/unless}}
      </:actions>
    </DPageSubheader>
    <AdminNav>
      <DNavItem
        class="admin-role__permissions-tab"
        @label="admin.roles.permissions_tab"
        @models={{array @role.id}}
        @route="adminRole.index"
      />
      <DNavItem
        class="admin-role__people-tab"
        @i18nLabel={{i18n "admin.roles.people_tab" count=@role.user_count}}
        @models={{array @role.id}}
        @route="adminRole.people"
      />
    </AdminNav>
  </template>
}
