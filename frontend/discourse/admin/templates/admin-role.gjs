import AdminDetailPage from "discourse/admin/components/admin-detail-page";
import AdminRoleHeader from "discourse/admin/components/admin-role-header";

export default <template>
  <AdminDetailPage @className="admin-role">
    <AdminRoleHeader @role={{@model.role}} />
    {{outlet}}
  </AdminDetailPage>
</template>
