import { service } from "@ember/service";
import { opensAdmin } from "discourse/lib/opens-admin";
import DiscourseRoute from "discourse/routes/discourse";

// Pages of the admin navigation (Home, features, History…). Admin-only
// unless a route allows moderators (who then see only what they can use).
export default class AdminNewNavigationRoute extends DiscourseRoute {
  @service currentUser;
  @service router;

  allowModerators = false;
  // People who only have the pages their roles give them.
  allowCollaborators = false;

  get allowed() {
    const user = this.currentUser;
    return Boolean(
      user?.admin ||
      (this.allowModerators && user?.moderator) ||
      (this.allowCollaborators && opensAdmin(user))
    );
  }

  beforeModel() {
    if (!this.allowed) {
      this.router.replaceWith("admin.dashboard");
    }
  }
}
