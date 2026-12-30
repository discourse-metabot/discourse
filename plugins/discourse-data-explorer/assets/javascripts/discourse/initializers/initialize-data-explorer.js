import { hasCollaboratorPermission } from "discourse/lib/opens-admin";
import { QueriesSchema } from "../data/schemas/queries.js";

export default {
  name: "initialize-data-explorer",
  initialize(container) {
    container.lookup("service:store").addPluralization("query", "queries");

    const currentUser = container.lookup("service:current-user");
    if (
      currentUser?.admin ||
      hasCollaboratorPermission(currentUser, "data_explorer.run") ||
      hasCollaboratorPermission(currentUser, "data_explorer.manage")
    ) {
      container
        .lookup("service:warp-store")
        .schema.registerResources([QueriesSchema]);
    }
  },
};
