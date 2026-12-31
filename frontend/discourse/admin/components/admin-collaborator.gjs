import { LinkTo } from "@ember/routing";
import AdminList from "discourse/admin/components/admin-list";
import { permissionLabel } from "discourse/admin/lib/collaborator-roles";
import BackButton from "discourse/components/back-button";
import DButton from "discourse/ui-kit/d-button";
import dAgeWithTooltip from "discourse/ui-kit/helpers/d-age-with-tooltip";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import { i18n } from "discourse-i18n";

const usage = ({ recent_uses: count }) =>
  count ? i18n("admin.roles.used", { count }) : i18n("admin.roles.not_used");

// What a role limits a permission to, by name.
const limit = (permission, { scope, targets }) => {
  if (!targets) {
    return;
  }
  const names = targets.map(({ name }) => name).join(", ");
  if (scope && scope !== "some") {
    return i18n(
      `admin.roles.permissions.${permission}.scopes.${scope}_limit${names ? "_and" : ""}`,
      { names }
    );
  }
  return i18n("admin.roles.limited_to", {
    names: names || i18n("admin.roles.limited_to_none"),
  });
};

// Spike: one person's roles, what they add up to and how much of it they use.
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
        {{#if @person.staff}}
          <span
            class="d-table-badge admin-collaborator__staff"
            title={{i18n "admin.roles.staff_title"}}
          ><span class="d-table-badge__content">{{i18n
                "admin.roles.staff"
              }}</span></span>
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
          {{#each permission.granted_by as |role|}}
            <li>
              <LinkTo
                @model={{role.id}}
                @route="adminRole"
              >{{role.name}}</LinkTo>
              {{#let (limit permission.id role) as |text|}}
                {{#if text}}
                  <span class="admin-collaborator__limit">{{text}}</span>
                {{/if}}
              {{/let}}
            </li>
          {{/each}}
        </ul>
      </cell.Detail>
      <cell.Detail @label={{i18n "admin.roles.usage"}}>{{usage
          permission
        }}</cell.Detail>
      <cell.Detail @label={{i18n "admin.roles.last_used"}}>
        {{#if permission.last_used_at}}
          {{dAgeWithTooltip permission.last_used_at format="medium"}}
        {{else}}
          {{i18n "admin.roles.never"}}
        {{/if}}
      </cell.Detail>
    </:row>
  </AdminList>
</template>;

export default AdminCollaborator;
