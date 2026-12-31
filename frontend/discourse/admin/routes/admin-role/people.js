import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

export default class AdminRolePeopleRoute extends DiscourseRoute {
  model() {
    const { role, collaborators } = this.modelFor("adminRole");
    return {
      role,
      people: collaborators.filter(({ roles }) =>
        roles.some(({ id }) => id === role.id)
      ),
    };
  }

  titleToken() {
    return i18n("admin.roles.people");
  }
}
