import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import AdminCollaboratorCell from "discourse/admin/components/admin-collaborator-cell";
import AdminConfigAreaEmptyList from "discourse/admin/components/admin-config-area-empty-list";
import AdminList from "discourse/admin/components/admin-list";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import EmailGroupUserChooser from "discourse/select-kit/components/email-group-user-chooser";
import DButton from "discourse/ui-kit/d-button";
import DSelectUser from "discourse/ui-kit/select/recipes/users/d-select-user";
import { i18n } from "discourse-i18n";

// Spike: who has a role. Adding and removing people saves right away.
export default class AdminRolePeople extends Component {
  @service router;
  @service siteSettings;
  @service toasts;

  @tracked picked = [];
  @tracked saving = false;

  get usernames() {
    return this.args.people.map(({ user }) => user.username);
  }

  @action
  pick(usernames) {
    this.picked = usernames;
  }

  @action
  async add() {
    const usernames = this.picked;
    if (await this.#change({ add: usernames })) {
      this.picked = [];
      this.#toast("people_added", { count: usernames.length });
    }
  }

  @action
  async remove({ user }) {
    if (await this.#change({ remove: [user.username] })) {
      this.#toast("person_removed", { username: user.username });
    }
  }

  async #change(data) {
    this.saving = true;
    try {
      await ajax(`/admin/collaborator-roles/${this.args.role.id}/people.json`, {
        type: "PUT",
        contentType: "application/json",
        data: JSON.stringify(data),
      });
      await this.router.refresh("adminRole");
      return true;
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.saving = false;
    }
  }

  #toast(key, options) {
    this.toasts.success({
      duration: "short",
      data: { message: i18n(`admin.roles.${key}`, options) },
    });
  }

  <template>
    <div class="admin-role-people__add">
      {{! TODO (select-kit-replacement-cleanup): Remove the legacy branch after rollout. }}
      {{#if this.siteSettings.enable_new_select_controls}}
        <DSelectUser
          @exclude={{this.usernames}}
          @multiple={{true}}
          @onChange={{this.pick}}
          @texts={{hash
            ariaLabel=(i18n "admin.roles.people_placeholder")
            placeholder=(i18n "admin.roles.people_placeholder")
          }}
          @value={{this.picked}}
        />
      {{else}}
        <EmailGroupUserChooser
          @onChange={{this.pick}}
          @options={{hash
            excludedUsernames=this.usernames
            filterPlaceholder="admin.roles.people_placeholder"
            includeGroups=false
            maximum=500
            none="admin.roles.people_placeholder"
          }}
          @value={{this.picked}}
        />
      {{/if}}
      <DButton
        class="btn-primary admin-role-people__add-button"
        @action={{this.add}}
        @disabled={{or this.saving (not this.picked.length)}}
        @label="admin.roles.add_people"
      />
    </div>
    {{#if @people.length}}
      <AdminList
        class="admin-role-people"
        @items={{@people}}
        @rowClass="admin-role-people__row"
      >
        <:head as |Header|>
          <Header>{{i18n "admin.roles.person"}}</Header>
          <Header />
        </:head>
        <:row as |person cell|>
          <AdminCollaboratorCell @person={{person}} />
          <cell.Controls>
            <DButton
              class="btn-default btn-small admin-role-people__remove"
              @action={{fn this.remove person}}
              @ariaLabel="admin.roles.remove_person"
              @disabled={{this.saving}}
              @label="admin.roles.remove"
            />
          </cell.Controls>
        </:row>
      </AdminList>
    {{else}}
      <AdminConfigAreaEmptyList @emptyLabel="admin.roles.role_without_people" />
    {{/if}}
  </template>
}
