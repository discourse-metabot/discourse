import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

// Anyone has a page here, with or without a role.
export default class AdminCollaboratorRoute extends DiscourseRoute {
  @service router;

  async model({ username }) {
    try {
      const { person } = await ajax(
        `/admin/collaborator-roles/people/${username}.json`
      );
      return person;
    } catch (error) {
      if (error.jqXHR?.status !== 404) {
        throw error;
      }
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
