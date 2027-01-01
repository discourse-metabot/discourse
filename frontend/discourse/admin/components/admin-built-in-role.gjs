import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { permissionLabel } from "discourse/admin/lib/collaborator-roles";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DToggleSwitch from "discourse/ui-kit/d-toggle-switch";
import { i18n } from "discourse-i18n";

// Spike: what Admin and Moderator let people do. Moderators' options are site
// settings, saved right away.
export default class AdminBuiltInRole extends Component {
  @service router;
  @service toasts;

  @tracked saving = false;

  get isModerator() {
    return this.args.role.id === "moderator";
  }

  @action
  async toggle({ setting, enabled }) {
    this.saving = true;
    try {
      await ajax(`/admin/site_settings/${setting}.json`, {
        type: "PUT",
        data: { [setting]: !enabled },
      });
      await this.router.refresh("adminRole");
      this.toasts.success({
        duration: "short",
        data: { message: i18n("admin.roles.option_saved") },
      });
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.saving = false;
    }
  }

  <template>
    <p class="admin-built-in-role__description">{{@role.description}}</p>
    {{#if this.isModerator}}
      <h3>{{i18n "admin.roles.moderator_options"}}</h3>
      <div class="admin-role-permissions --options">
        {{#each @moderatorPermissions key="id" as |option|}}
          <div
            class="admin-role-permissions__row"
            data-permission={{option.id}}
          >
            <DToggleSwitch
              aria-label={{permissionLabel option.id}}
              disabled={{this.saving}}
              @state={{option.enabled}}
              {{on "click" (fn this.toggle option)}}
            />
            <span>{{permissionLabel option.id}}</span>
          </div>
        {{/each}}
      </div>
    {{else}}
      <p>{{i18n "admin.roles.admin_everything"}}</p>
    {{/if}}
  </template>
}
