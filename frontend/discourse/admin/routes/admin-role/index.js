import DiscourseRoute from "discourse/routes/discourse";

export default class AdminRoleIndexRoute extends DiscourseRoute {
  model() {
    return this.modelFor("adminRole");
  }
}
