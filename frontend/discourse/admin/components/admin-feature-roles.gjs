import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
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
import DPageSubheader from "discourse/ui-kit/d-page-subheader";
import DTableHeaderToggle from "discourse/ui-kit/d-table-header-toggle";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

// Spike: Roles › Roles, the roles and what each lets people do. A
// permission's tag filters the list to the roles that have it.
export default class AdminFeatureRoles extends Component {
  @service router;

  @tracked data = null;

  sort = new ListSort(this.args.queryParams, this.router);

  get isEmpty() {
    return !this.data?.roles.length;
  }

  get permissionOptions() {
    return [
      {
        value: "all",
        label: i18n("admin.roles.all_permissions"),
        filterFn: () => true,
      },
      ...this.data.permissions.map(({ id }) => ({
        value: id,
        label: permissionLabel(id),
        filterFn: ({ permissions }) => permissions.some((p) => p.id === id),
      })),
    ];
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

  @action
  permissionHref({ id }) {
    return applyQueryParams(
      this.router.currentURL || "/admin/features/roles/roles",
      { permission: id }
    );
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
        <DFilterControls
          @array={{this.sort.apply this.data.roles}}
          @dropdownFilterQueryParam="permission"
          @dropdownOptions={{this.permissionOptions}}
          @inputPlaceholder={{i18n "admin.roles.search_roles"}}
          @noResultsMessage={{i18n "admin.roles.no_matching_roles"}}
          @searchableProps={{array "name" "description"}}
          @textFilterQueryParam="filter"
        >
          <:content as |roles|>
            <AdminList
              class="admin-roles-list"
              @itemKey="id"
              @items={{roles}}
              @rowClass="admin-roles-list__row"
            >
              <:head as |Header|>
                <Header>
                  <DTableHeaderToggle
                    @asc={{this.sort.asc}}
                    @automatic={{true}}
                    @field="name"
                    @labelKey="admin.roles.role"
                    @onToggle={{this.sort.toggle}}
                    @order={{this.sort.order}}
                  />
                </Header>
                <Header>
                  <DTableHeaderToggle
                    @asc={{this.sort.asc}}
                    @automatic={{true}}
                    @field="people"
                    @labelKey="admin.roles.people"
                    @onToggle={{this.sort.toggle}}
                    @order={{this.sort.order}}
                  />
                </Header>
                <Header />
              </:head>
              <:row as |role cell|>
                <cell.Overview
                  @about={{role.description}}
                  @model={{role.id}}
                  @name={{role.name}}
                  @route="adminRole"
                >
                  <:badges>
                    {{#each role.permissions as |permission|}}
                      <cell.Badge
                        class="admin-roles-list__permission"
                        data-permission={{permission.id}}
                        title={{i18n
                          (if
                            (this.isFullTrust permission)
                            "admin.roles.filter_by_full_trust"
                            "admin.roles.filter_by_permission"
                          )
                        }}
                        @href={{this.permissionHref permission}}
                      >
                        {{#if (this.isFullTrust permission)}}
                          {{dIcon "triangle-exclamation"}}
                        {{/if}}
                        {{permissionLabel permission.id}}
                      </cell.Badge>
                    {{/each}}
                  </:badges>
                </cell.Overview>
                <cell.Detail
                  class="admin-roles-list__people"
                  @label={{i18n "admin.roles.people"}}
                >
                  {{#if role.user_count}}
                    <LinkTo
                      title={{i18n "admin.roles.show_people" role=role.name}}
                      @models={{array "roles" "collaborators"}}
                      @query={{hash role=role.id}}
                      @route="adminFeatures.item.tab"
                    >{{role.user_count}}</LinkTo>
                  {{else}}
                    0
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
          </:content>
        </DFilterControls>
      {{/if}}
    </AdminLoadedContent>
  </template>
}
