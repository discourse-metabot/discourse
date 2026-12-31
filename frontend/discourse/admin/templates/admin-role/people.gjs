import AdminRolePeople from "discourse/admin/components/admin-role-people";

export default <template>
  <AdminRolePeople @people={{@model.people}} @role={{@model.role}} />
</template>
