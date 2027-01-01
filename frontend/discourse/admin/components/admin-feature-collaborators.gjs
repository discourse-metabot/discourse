import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import AdminCollaboratorCell from "discourse/admin/components/admin-collaborator-cell";
import AdminList from "discourse/admin/components/admin-list";
import AdminLoadedContent from "discourse/admin/components/admin-loaded-content";
import {
  ListSort,
  permissionLabel,
} from "discourse/admin/lib/collaborator-roles";
import { ajax } from "discourse/lib/ajax";
import { applyQueryParams } from "discourse/lib/url";
import DButton from "discourse/ui-kit/d-button";
import DEmptyState from "discourse/ui-kit/d-empty-state";
import DFilterControls from "discourse/ui-kit/d-filter-controls";
import DTableHeaderToggle from "discourse/ui-kit/d-table-header-toggle";
import dAgeWithTooltip from "discourse/ui-kit/helpers/d-age-with-tooltip";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

const FILTER_PARAMS = { role: "role", permission: "permission" };

// What someone's built-in role gives them isn't spelled out in the list.
const ownPermissions = ({ permissions }) =>
  permissions.filter(({ granted_by }) =>
    granted_by.some(({ kind }) => kind !== "built_in")
  );

// Only uses of what a custom role gives are counted.
const isCounted = ({ roles }) => roles.some(({ kind }) => !kind);

// Spike: Roles › People, everyone with a role. Each opens their own page,
// with what they used their roles for (AdminCollaborator).
export default class AdminFeatureCollaborators extends Component {
  @service router;

  @tracked data = null;

  sort = new ListSort(this.args.queryParams, this.router);

  get filterOptions() {
    const has = (key, id) => (person) =>
      person[key].some((held) => String(held.id) === id);
    return {
      role: [
        {
          value: "all",
          label: i18n("admin.roles.all_roles"),
          filterFn: () => true,
        },
        ...this.data.roles.map(({ id, name }) => ({
          value: String(id),
          label: name,
          filterFn: has("roles", String(id)),
        })),
      ],
      permission: [
        {
          value: "all",
          label: i18n("admin.roles.all_permissions"),
          filterFn: () => true,
        },
        ...[...this.data.permissions, ...this.data.moderator_permissions].map(
          ({ id }) => ({
            value: id,
            label: permissionLabel(id),
            filterFn: has("permissions", id),
          })
        ),
      ],
    };
  }

  @action
  async load() {
    this.data = await ajax("/admin/collaborator-roles.json");
  }

  @action
  filterHref(param, { id }) {
    return applyQueryParams(
      this.router.currentURL || "/admin/features/roles/collaborators",
      { [param]: id }
    );
  }

  <template>
    <AdminLoadedContent @load={{this.load}} @loaded={{this.data}}>
      {{#if this.data.collaborators.length}}
        <DFilterControls
          @array={{this.sort.apply this.data.collaborators}}
          @dropdownFilterQueryParams={{FILTER_PARAMS}}
          @dropdownOptions={{this.filterOptions}}
          @filterDropdownsExpanded={{true}}
          @inputPlaceholder={{i18n "admin.roles.search_people"}}
          @noResultsMessage={{i18n "admin.roles.no_matching_people"}}
          @searchableProps={{array "user.username" "user.name"}}
          @textFilterQueryParam="filter"
        >
          <:content as |people|>
            <p class="admin-collaborators__count" role="status">
              {{i18n "admin.roles.count" count=people.length}}
            </p>
            <AdminList
              class="admin-collaborators-list"
              @items={{people}}
              @rowClass="admin-collaborators-list__row"
            >
              <:head as |Header|>
                <Header>
                  <DTableHeaderToggle
                    @asc={{this.sort.asc}}
                    @automatic={{true}}
                    @field="username"
                    @labelKey="admin.roles.person"
                    @onToggle={{this.sort.toggle}}
                    @order={{this.sort.order}}
                  />
                </Header>
                <Header>
                  <DTableHeaderToggle
                    @asc={{this.sort.asc}}
                    @automatic={{true}}
                    @field="last_used"
                    @labelKey="admin.roles.last_used"
                    @onToggle={{this.sort.toggle}}
                    @order={{this.sort.order}}
                  />
                </Header>
                <Header />
              </:head>
              <:row as |person cell|>
                <AdminCollaboratorCell @person={{person}}>
                  <:badges>
                    {{#each person.roles as |role|}}
                      <cell.Badge
                        class="admin-collaborators-list__role"
                        data-role={{role.id}}
                        title={{i18n "admin.roles.filter_by_role"}}
                        @href={{this.filterHref "role" role}}
                      >
                        {{dIcon (if role.kind "shield-halved" "user")}}
                        {{role.name}}
                      </cell.Badge>
                    {{/each}}
                    {{#each (ownPermissions person) as |permission|}}
                      <cell.Badge
                        class="admin-collaborators-list__permission"
                        data-permission={{permission.id}}
                        title={{i18n "admin.roles.filter_people_by_permission"}}
                        @href={{this.filterHref "permission" permission}}
                      >{{permissionLabel permission.id}}</cell.Badge>
                    {{/each}}
                  </:badges>
                </AdminCollaboratorCell>
                <cell.Detail
                  class="admin-collaborators-list__last-used"
                  @label={{i18n "admin.roles.last_used"}}
                >
                  {{#if person.last_used_at}}
                    {{dAgeWithTooltip person.last_used_at format="medium"}}
                  {{else if (isCounted person)}}
                    {{i18n "admin.roles.never"}}
                  {{else}}
                    –
                  {{/if}}
                </cell.Detail>
                <cell.Controls>
                  <DButton
                    class="btn-default btn-small admin-collaborators-list__view"
                    @label="admin.roles.view"
                    @route="adminCollaborator"
                    @routeModels={{person.user.username}}
                  />
                </cell.Controls>
              </:row>
            </AdminList>
          </:content>
        </DFilterControls>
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
