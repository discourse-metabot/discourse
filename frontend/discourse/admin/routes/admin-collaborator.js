import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class AdminCollaboratorRoute extends DiscourseRoute {
  @service router;

  async model({ username }) {
    const { collaborators } = await ajax("/admin/collaborator-roles.json");
    return collaborators.find(
      ({ user }) => user.username.toLowerCase() === username.toLowerCase()
    );
  }

  // Someone whose last role is gone has no page here.
  afterModel(person) {
    if (!person) {
      this.router.replaceWith(
        "adminFeatures.item.tab",
        "roles",
        "collaborators"
      );
    }
  }

  titleToken() {
    return this.currentModel?.user.username;
  }
}
