import AdminCollaborator from "discourse/admin/components/admin-collaborator";
import AdminDetailPage from "discourse/admin/components/admin-detail-page";

export default <template>
  <AdminDetailPage @className="admin-collaborator">
    <AdminCollaborator @person={{@model}} />
  </AdminDetailPage>
</template>
