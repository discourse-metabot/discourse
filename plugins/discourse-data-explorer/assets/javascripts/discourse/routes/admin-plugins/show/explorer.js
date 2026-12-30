import { RouteException } from "discourse/controllers/exception";
import { hasCollaboratorPermission } from "discourse/lib/opens-admin";
import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

export default class extends DiscourseRoute {
  beforeModel() {
    const allowed =
      this.currentUser?.admin ||
      ["data_explorer.run", "data_explorer.manage"].some((permission) =>
        hasCollaboratorPermission(this.currentUser, permission)
      );
    if (!allowed) {
      throw new RouteException({
        status: 403,
        desc: i18n("explorer.admins_only"),
      });
    }
  }

  titleToken() {
    return i18n("explorer.queries");
  }
}
