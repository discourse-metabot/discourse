import Component from "@glimmer/component";
import { service } from "@ember/service";
import AdminFeatureCard from "discourse/admin/components/admin-feature-card";
import { visibleAdminIaSections } from "discourse/admin/lib/admin-ia-registry";
import { i18n } from "discourse-i18n";

// Spike: Home for people who have only the admin pages their roles give them.
export default class AdminCollaboratorHome extends Component {
  @service currentUser;

  get features() {
    return visibleAdminIaSections(this.currentUser).flatMap((section) =>
      section.items
        .filter((item) => !item.shortcut)
        .map((item) => ({ item, section }))
    );
  }

  <template>
    <div class="admin-home admin-collaborator-home">
      <h1 class="admin-collaborator-home__title">{{i18n
          "admin.roles.home.title"
        }}</h1>
      <p>{{i18n "admin.roles.home.description"}}</p>
      <div class="admin-feature-grid">
        {{#each this.features as |feature|}}
          <AdminFeatureCard
            @item={{feature.item}}
            @section={{feature.section}}
          />
        {{/each}}
      </div>
    </div>
  </template>
}
