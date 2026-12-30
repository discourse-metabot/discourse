import AdminDetailPage from "discourse/admin/components/admin-detail-page";
import AdminRoleForm from "discourse/admin/components/admin-role-form";

export default <template>
  <AdminDetailPage @className="admin-role">
    {{#each (array @model) key="@identity" as |model|}}
      <AdminRoleForm @permissions={{model.permissions}} @role={{model.role}} />
    {{/each}}
  </AdminDetailPage>
</template>
