import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { LinkTo } from "@ember/routing";
import AdminList from "discourse/admin/components/admin-list";
import AdminLoadedContent from "discourse/admin/components/admin-loaded-content";
import { permissionLabel } from "discourse/admin/lib/collaborator-roles";
import { ajax } from "discourse/lib/ajax";
import DEmptyState from "discourse/ui-kit/d-empty-state";
import dAgeWithTooltip from "discourse/ui-kit/helpers/d-age-with-tooltip";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import { i18n } from "discourse-i18n";

const usage = ({ recent_uses: count }) =>
  count ? i18n("admin.roles.used", { count }) : i18n("admin.roles.not_used");

// Spike: Roles › People, everyone with a role and what they used it for.
export default class AdminFeatureCollaborators extends Component {
  @tracked collaborators = null;

  @action
  async load() {
    const { collaborators } = await ajax("/admin/collaborator-roles.json");
    this.collaborators = collaborators;
  }

  <template>
    <AdminLoadedContent @load={{this.load}} @loaded={{this.collaborators}}>
      {{#if this.collaborators.length}}
        <p class="admin-collaborators__count">
          {{i18n "admin.roles.count" count=this.collaborators.length}}
        </p>
        <AdminList
          class="admin-collaborators-list"
          @items={{this.collaborators}}
          @rowClass="admin-collaborators-list__row"
        >
          <:head as |Header|>
            <Header>{{i18n "admin.roles.person"}}</Header>
            <Header>{{i18n "admin.roles.roles"}}</Header>
            <Header>{{i18n "admin.roles.lets_them"}}</Header>
            <Header>{{i18n "admin.roles.last_used"}}</Header>
          </:head>
          <:row as |person cell|>
            <td class="d-table__cell --overview">
              <LinkTo
                class="admin-collaborators-list__person"
                @models={{array person.user.id person.user.username}}
                @route="adminUser"
              >
                {{dAvatar person.user imageSize="small"}}
                <span>{{person.user.username}}</span>
              </LinkTo>
              {{#if person.staff}}
                <cell.Badge title={{i18n "admin.roles.staff_title"}}>{{i18n
                    "admin.roles.staff"
                  }}</cell.Badge>
              {{/if}}
            </td>
            <cell.Detail @label={{i18n "admin.roles.roles"}}>
              <ul class="admin-roles-list__permissions">
                {{#each person.roles as |role|}}
                  <li><LinkTo
                      @model={{role.id}}
                      @route="adminRole"
                    >{{role.name}}</LinkTo></li>
                {{/each}}
              </ul>
            </cell.Detail>
            <cell.Detail @label={{i18n "admin.roles.lets_them"}}>
              <ul class="admin-roles-list__permissions">
                {{#each person.permissions as |permission|}}
                  <li>
                    {{permissionLabel permission.id}}
                    <span class="admin-collaborators-list__usage">{{usage
                        permission
                      }}</span>
                  </li>
                {{/each}}
              </ul>
            </cell.Detail>
            <cell.Detail @label={{i18n "admin.roles.last_used"}}>
              {{#if person.last_used_at}}
                {{dAgeWithTooltip person.last_used_at format="medium"}}
              {{else}}
                {{i18n "admin.roles.never"}}
              {{/if}}
            </cell.Detail>
          </:row>
        </AdminList>
      {{else}}
        <DEmptyState
          @body={{i18n "admin.roles.no_people"}}
          @identifier="admin-collaborators"
          @title={{i18n "admin.roles.no_people_title"}}
        />
      {{/if}}
    </AdminLoadedContent>
  </template>
}
