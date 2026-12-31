import AdminDetailPage from "discourse/admin/components/admin-detail-page";
import AdminRoleForm from "discourse/admin/components/admin-role-form";
import BackButton from "discourse/components/back-button";

export default <template>
  <AdminDetailPage @className="admin-role">
    <BackButton
      @label="admin.roles.back"
      @models={{array "roles" "roles"}}
      @route="adminFeatures.item.tab"
    />
    {{#each (array @model) key="@identity" as |model|}}
      <AdminRoleForm @permissions={{model.permissions}} />
    {{/each}}
  </AdminDetailPage>
</template>
