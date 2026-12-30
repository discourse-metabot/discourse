import AdminCollaboratorHome from "discourse/admin/components/admin-collaborator-home";
import AdminHome from "discourse/admin/components/admin-home";

export default <template>
  {{#if @controller.currentUser.staff}}
    <AdminHome />
  {{else}}
    <AdminCollaboratorHome />
  {{/if}}
</template>
