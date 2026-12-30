import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import AdminList from "discourse/admin/components/admin-list";
import AdminLoadedContent from "discourse/admin/components/admin-loaded-content";
import { rolePermissionLabel } from "discourse/admin/lib/collaborator-roles";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import DEmptyState from "discourse/ui-kit/d-empty-state";
import DPageSubheader from "discourse/ui-kit/d-page-subheader";
import dAgeWithTooltip from "discourse/ui-kit/helpers/d-age-with-tooltip";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import { i18n } from "discourse-i18n";

const MAX_AVATARS = 5;

// Spike: Roles › Roles, the roles and what each lets people do.
export default class AdminFeatureRoles extends Component {
  @service router;

  @tracked data = null;

  get isEmpty() {
    return !this.data?.roles.length;
  }

  @action
  async load() {
    this.data = await ajax("/admin/collaborator-roles.json");
  }

  @action
  add() {
    this.router.transitionTo("adminRoleNew");
  }

  @action
  isFullTrust({ id }) {
    return this.data.permissions.find((p) => p.id === id)?.full_trust;
  }

  firstUsers(users) {
    return users.slice(0, MAX_AVATARS);
  }

  moreUsers(users) {
    return users.length > MAX_AVATARS ? `+${users.length - MAX_AVATARS}` : null;
  }

  <template>
    <DPageSubheader @hideActions={{this.isEmpty}}>
      <:actions as |actions|>
        <actions.Primary
          @icon="plus"
          @label="admin.roles.add"
          @route="adminRoleNew"
        />
      </:actions>
    </DPageSubheader>
    <AdminLoadedContent @load={{this.load}} @loaded={{this.data}}>
      {{#if this.isEmpty}}
        <DEmptyState
          @body={{i18n "admin.roles.empty"}}
          @ctaAction={{this.add}}
          @ctaLabel={{i18n "admin.roles.add"}}
          @identifier="admin-roles"
          @title={{i18n "admin.roles.empty_title"}}
        />
      {{else}}
        <AdminList
          class="admin-roles-list"
          @itemKey="id"
          @items={{this.data.roles}}
          @rowClass="admin-roles-list__row"
        >
          <:head as |Header|>
            <Header>{{i18n "admin.roles.role"}}</Header>
            <Header>{{i18n "admin.roles.lets_people"}}</Header>
            <Header>{{i18n "admin.roles.people"}}</Header>
            <Header>{{i18n "admin.roles.last_used"}}</Header>
            <Header />
          </:head>
          <:row as |role cell|>
            <cell.Overview
              @about={{role.description}}
              @model={{role.id}}
              @name={{role.name}}
              @route="adminRole"
            />
            <cell.Detail @label={{i18n "admin.roles.lets_people"}}>
              <ul class="admin-roles-list__permissions">
                {{#each role.permissions as |permission|}}
                  <li>
                    {{rolePermissionLabel permission}}
                    {{#if (this.isFullTrust permission)}}
                      <cell.Badge
                        class="admin-roles-list__full-trust"
                        title={{i18n "admin.roles.form.full_trust"}}
                      >{{i18n "admin.roles.full_trust_badge"}}</cell.Badge>
                    {{/if}}
                  </li>
                {{/each}}
              </ul>
            </cell.Detail>
            <cell.Detail @label={{i18n "admin.roles.people"}}>
              <span class="admin-roles-list__people">
                {{#each (this.firstUsers role.users) as |user|}}
                  {{dAvatar user imageSize="tiny"}}
                {{else}}
                  –
                {{/each}}
                {{this.moreUsers role.users}}
              </span>
            </cell.Detail>
            <cell.Detail @label={{i18n "admin.roles.last_used"}}>
              {{#if role.last_used_at}}
                {{dAgeWithTooltip role.last_used_at format="medium"}}
              {{else}}
                {{i18n "admin.roles.never"}}
              {{/if}}
            </cell.Detail>
            <cell.Controls>
              <DButton
                class="btn-default btn-small admin-roles-list__edit"
                @label="admin.roles.edit"
                @route="adminRole"
                @routeModels={{role.id}}
              />
            </cell.Controls>
          </:row>
        </AdminList>
      {{/if}}
    </AdminLoadedContent>
  </template>
}
