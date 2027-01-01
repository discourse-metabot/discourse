import AdminRolePeople from "discourse/admin/components/admin-role-people";

export default <template>
  <AdminRolePeople @assignments={{@model.assignments}} @role={{@model.role}} />
</template>
