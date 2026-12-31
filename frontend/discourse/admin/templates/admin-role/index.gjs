import AdminRoleForm from "discourse/admin/components/admin-role-form";

export default <template>
  {{#each (array @model) key="@identity" as |model|}}
    <AdminRoleForm @permissions={{model.permissions}} @role={{model.role}} />
  {{/each}}
</template>
