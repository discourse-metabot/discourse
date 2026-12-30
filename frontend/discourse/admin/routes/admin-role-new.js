import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

export default class AdminRoleNewRoute extends DiscourseRoute {
  async model() {
    const { permissions } = await ajax("/admin/collaborator-roles.json");
    return { permissions };
  }

  titleToken() {
    return i18n("admin.roles.add");
  }
}
