import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class AdminRoleRoute extends DiscourseRoute {
  @service router;

  async model({ role_id }) {
    const { permissions, roles, collaborators } = await ajax(
      "/admin/collaborator-roles.json"
    );
    return {
      permissions,
      collaborators,
      role: roles.find(({ id }) => id === +role_id),
    };
  }

  afterModel({ role }) {
    if (!role) {
      this.router.replaceWith("adminFeatures.item.tab", "roles", "roles");
    }
  }

  titleToken() {
    return this.currentModel?.role?.name;
  }
}
