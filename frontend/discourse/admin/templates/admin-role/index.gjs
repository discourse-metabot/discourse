import AdminBuiltInRole from "discourse/admin/components/admin-built-in-role";
import AdminRoleForm from "discourse/admin/components/admin-role-form";

export default <template>
  {{#if @model.role.built_in}}
    <AdminBuiltInRole
      @moderatorPermissions={{@model.moderatorPermissions}}
      @role={{@model.role}}
    />
  {{else}}
    {{#each (array @model) key="@identity" as |model|}}
      <AdminRoleForm @permissions={{model.permissions}} @role={{model.role}} />
    {{/each}}
  {{/if}}
</template>
