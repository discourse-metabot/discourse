import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

export default class AdminRolePeopleRoute extends DiscourseRoute {
  async model() {
    const { role } = this.modelFor("adminRole");
    const { assignments } = await ajax(
      `/admin/collaborator-roles/${role.id}/assignments.json`
    );
    return { role, assignments };
  }

  titleToken() {
    return i18n("admin.roles.people");
  }
}
