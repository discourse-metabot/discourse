import { concat } from "@ember/helper";
import { LinkTo } from "@ember/routing";
import AdminList from "discourse/admin/components/admin-list";
import {
  endDate,
  keyAccess,
  limitText,
  permissionLabel,
} from "discourse/admin/lib/collaborator-roles";
import BackButton from "discourse/components/back-button";
import getURL from "discourse/lib/get-url";
import DButton from "discourse/ui-kit/d-button";
import dAgeWithTooltip from "discourse/ui-kit/helpers/d-age-with-tooltip";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import { i18n } from "discourse-i18n";

const usage = ({ recent_uses: count }) => {
  if (count === null) {
    return i18n("admin.roles.not_counted");
  }
  return count
    ? i18n("admin.roles.used", { count })
    : i18n("admin.roles.not_used");
};
const settingURL = (name) =>
  getURL(`/admin/site_settings/category/all_results?filter=${name}`);
const given = ({ group }) =>
  group
    ? i18n("admin.roles.given_to_group", { group: group.name })
    : i18n("admin.roles.given_directly");

const Tag = <template>
  <span class="d-table-badge" ...attributes><span
      class="d-table-badge__content"
    >{{yield}}</span></span>
</template>;

// Where a permission comes from: a built-in role, a custom one, or a group.
const Source = <template>
  {{#if (eq @source.kind "group")}}
    <a href={{getURL (concat "/g/" @source.name)}}>{{i18n "admin.roles.group"}}
      {{@source.name}}</a>
    {{#if @source.setting}}
      <a class="admin-collaborator__limit" href={{settingURL @source.setting}}>
        {{i18n "admin.roles.from_setting"}}
      </a>
    {{/if}}
  {{else}}
    <LinkTo @model={{@source.id}} @route="adminRole">{{@source.name}}</LinkTo>
    {{#if @source.via}}
      {{i18n "admin.roles.through_group" group=@source.via}}
    {{/if}}
  {{/if}}
  {{#let (limitText @permission @source) as |text|}}
    {{#if text}}
      <span class="admin-collaborator__limit">{{text}}</span>
    {{/if}}
  {{/let}}
</template>;

// Spike: everything one person can do and why: their roles, the admin tasks
// those and their groups give them, and the keys, apps and workflows that can
// act for them.
const AdminCollaborator = <template>
  <BackButton
    @label="admin.roles.back_to_people"
    @models={{array "roles" "collaborators"}}
    @route="adminFeatures.item.tab"
  />
  <div class="admin-collaborator__header">
    {{dAvatar @person.user imageSize="large"}}
    <div>
      <h2 class="admin-collaborator__username">
        {{@person.user.username}}
        {{#if @person.bot}}
          <Tag class="admin-collaborator__bot">{{i18n "admin.roles.bot"}}</Tag>
        {{/if}}
      </h2>
      {{#if @person.user.name}}
        <div class="admin-collaborator__name">{{@person.user.name}}</div>
      {{/if}}
    </div>
    <DButton
      class="btn-default btn-small admin-collaborator__user"
      @label="admin.roles.open_user"
      @route="adminUser"
      @routeModels={{array @person.user.id @person.user.username}}
    />
  </div>

  <section class="admin-collaborator__section">
    <h3>{{i18n "admin.roles.access.roles"}}</h3>
    {{#if @person.assignments.length}}
      <AdminList
        class="admin-collaborator__assignments"
        @items={{@person.assignments}}
        @rowClass="admin-collaborator__assignment"
      >
        <:head as |Header|>
          <Header>{{i18n "admin.roles.role"}}</Header>
          <Header>{{i18n "admin.roles.given"}}</Header>
          <Header>{{i18n "admin.roles.ends"}}</Header>
        </:head>
        <:row as |assignment cell|>
          <td class="d-table__cell --overview">
            <LinkTo
              class="d-table__overview-name"
              @model={{assignment.role.id}}
              @route="adminRole"
            >{{assignment.role.name}}</LinkTo>
          </td>
          <cell.Detail @label={{i18n "admin.roles.given"}}>{{given
              assignment
            }}</cell.Detail>
          <cell.Detail @label={{i18n "admin.roles.ends"}}>
            {{#if assignment.expires_at}}
              {{endDate assignment.expires_at}}
            {{else}}
              {{i18n "admin.roles.ends_never"}}
            {{/if}}
          </cell.Detail>
        </:row>
      </AdminList>
    {{else}}
      <p>{{i18n "admin.roles.access.no_roles"}}</p>
    {{/if}}
  </section>

  <section class="admin-collaborator__section">
    <h3>{{i18n "admin.roles.access.permissions"}}</h3>
    {{#if (eq @person.built_in "admin")}}
      <p>{{i18n "admin.roles.access.everything"}}</p>
    {{/if}}
    <p class="admin-collaborator__about">{{i18n
        "admin.roles.access.permissions_description"
      }}</p>
    {{#if @person.permissions.length}}
      <AdminList
        class="admin-collaborator__permissions"
        @itemKey="id"
        @items={{@person.permissions}}
        @rowClass="admin-collaborator__permission"
      >
        <:head as |Header|>
          <Header>{{i18n "admin.roles.permission"}}</Header>
          <Header>{{i18n "admin.roles.granted_by"}}</Header>
          <Header>{{i18n "admin.roles.usage"}}</Header>
          <Header>{{i18n "admin.roles.last_used"}}</Header>
        </:head>
        <:row as |permission cell|>
          <td class="d-table__cell --overview">
            <span class="d-table__overview-name">{{permissionLabel
                permission.id
              }}</span>
          </td>
          <cell.Detail @label={{i18n "admin.roles.granted_by"}}>
            <ul class="admin-collaborator__roles">
              {{#each permission.granted_by as |source|}}
                <li><Source
                    @permission={{permission.id}}
                    @source={{source}}
                  /></li>
              {{/each}}
            </ul>
          </cell.Detail>
          <cell.Detail @label={{i18n "admin.roles.usage"}}>{{usage
              permission
            }}</cell.Detail>
          <cell.Detail @label={{i18n "admin.roles.last_used"}}>
            {{#if permission.last_used_at}}
              {{dAgeWithTooltip permission.last_used_at format="medium"}}
            {{else if (eq permission.recent_uses null)}}
              –
            {{else}}
              {{i18n "admin.roles.never"}}
            {{/if}}
          </cell.Detail>
        </:row>
      </AdminList>
    {{else}}
      <p>{{i18n "admin.roles.access.no_permissions"}}</p>
    {{/if}}
  </section>

  <section class="admin-collaborator__section">
    <h3>{{i18n "admin.roles.access.keys"}}</h3>
    <p class="admin-collaborator__about">{{i18n
        "admin.roles.access.keys_description"
      }}</p>
    {{#if @person.keys.length}}
      <AdminList
        class="admin-collaborator__keys"
        @itemKey="kind"
        @items={{@person.keys}}
        @rowClass="admin-collaborator__key"
      >
        <:head as |Header|>
          <Header>{{i18n "admin.roles.access.name"}}</Header>
          <Header>{{i18n "admin.roles.access.can_use"}}</Header>
          <Header>{{i18n "admin.roles.last_used"}}</Header>
        </:head>
        <:row as |key cell|>
          <td class="d-table__cell --overview">
            {{#if key.url}}
              <a
                class="d-table__overview-name"
                href={{getURL key.url}}
              >{{key.name}}</a>
            {{else}}
              <span class="d-table__overview-name">{{key.name}}</span>
            {{/if}}
            <span class="d-table__overview-about">{{i18n
                (concat "admin.roles.access.kinds." key.kind)
              }}</span>
          </td>
          <cell.Detail @label={{i18n "admin.roles.access.can_use"}}>
            {{#let (keyAccess key) as |access|}}
              {{access.main}}
              {{#if access.other}}
                <span class="admin-collaborator__limit">{{access.other}}</span>
              {{/if}}
            {{/let}}
          </cell.Detail>
          <cell.Detail @label={{i18n "admin.roles.last_used"}}>
            {{#if key.last_used_at}}
              {{dAgeWithTooltip key.last_used_at format="medium"}}
            {{else if (eq key.access "acting")}}
              –
            {{else}}
              {{i18n "admin.roles.never"}}
            {{/if}}
          </cell.Detail>
        </:row>
      </AdminList>
    {{else}}
      <p>{{i18n "admin.roles.access.no_keys"}}</p>
    {{/if}}
  </section>
</template>;

export default AdminCollaborator;
