import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import AdminCollaboratorCell from "discourse/admin/components/admin-collaborator-cell";
import AdminConfigAreaEmptyList from "discourse/admin/components/admin-config-area-empty-list";
import AdminFilterSelect from "discourse/admin/components/admin-filter-select";
import AdminList from "discourse/admin/components/admin-list";
import AdminRolePicker from "discourse/admin/components/admin-role-picker";
import { endDate } from "discourse/admin/lib/collaborator-roles";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

const TIMEFRAMES = ["forever", "day", "week", "month"];

const nameOf = ({ user }) => user.username;

// Spike: the people and bots that have a role. Adding and removing them saves
// right away. Admins and moderators are only listed.
export default class AdminRolePeople extends Component {
  @service router;
  @service toasts;

  @tracked picked = [];
  @tracked timeframe = TIMEFRAMES[0];
  @tracked saving = false;

  get timeframes() {
    return TIMEFRAMES.map((id) => ({
      id,
      name: i18n(`admin.roles.timeframe.${id}`),
    }));
  }

  @action
  async load(term) {
    const { assignees } = await ajax(
      "/admin/collaborator-roles/assignees.json",
      { data: { term } }
    );
    const held = new Set(this.args.assignments.map(nameOf));
    return assignees.filter(({ id }) => !held.has(id));
  }

  @action
  pick(records) {
    this.picked = records ?? [];
  }

  @action
  setTimeframe(timeframe) {
    this.timeframe = timeframe;
  }

  @action
  async add() {
    const { picked, timeframe } = this;
    const names = picked.map(({ id }) => id);
    if (await this.#change({ add: names, timeframe })) {
      this.picked = [];
      this.#toast("people_added", { count: names.length });
    }
  }

  @action
  async remove(assignment) {
    const name = nameOf(assignment);
    if (await this.#change({ remove: [name] })) {
      this.#toast("person_removed", { username: name });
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
    {{#if @role.built_in}}
      <p class="admin-built-in-role__description">{{i18n
          "admin.roles.built_in_people"
        }}</p>
    {{else}}
      <div class="admin-role-people__add">
        <AdminRolePicker
          class="admin-role-people__picker"
          @label={{i18n "admin.roles.people_placeholder"}}
          @load={{this.load}}
          @onChange={{this.pick}}
          @value={{this.picked}}
        />
        <AdminFilterSelect
          class="admin-role-people__timeframe"
          @label={{i18n "admin.roles.lasts"}}
          @onChange={{this.setTimeframe}}
          @options={{this.timeframes}}
          @value={{this.timeframe}}
        />
        <DButton
          class="btn-primary admin-role-people__add-button"
          @action={{this.add}}
          @disabled={{or this.saving (not this.picked.length)}}
          @label="admin.roles.add_people"
        />
      </div>
    {{/if}}
    {{#if @assignments.length}}
      <AdminList
        class="admin-role-people"
        @items={{@assignments}}
        @rowClass="admin-role-people__row"
      >
        <:head as |Header|>
          <Header>{{i18n "admin.roles.access.name"}}</Header>
          {{#unless @role.built_in}}
            <Header>{{i18n "admin.roles.ends"}}</Header>
            <Header />
          {{/unless}}
        </:head>
        <:row as |assignment cell|>
          <AdminCollaboratorCell @person={{assignment}} />
          {{#unless @role.built_in}}
            <cell.Detail
              class="admin-role-people__ends"
              @label={{i18n "admin.roles.ends"}}
            >
              {{#if assignment.expires_at}}
                {{endDate assignment.expires_at}}
              {{else}}
                {{i18n "admin.roles.ends_never"}}
              {{/if}}
            </cell.Detail>
            <cell.Controls>
              <DButton
                class="btn-default btn-small admin-role-people__remove"
                @action={{fn this.remove assignment}}
                @ariaLabel="admin.roles.remove_person"
                @disabled={{this.saving}}
                @label="admin.roles.remove"
              />
            </cell.Controls>
          {{/unless}}
        </:row>
      </AdminList>
    {{else}}
      <AdminConfigAreaEmptyList @emptyLabel="admin.roles.role_without_people" />
    {{/if}}
  </template>
}
