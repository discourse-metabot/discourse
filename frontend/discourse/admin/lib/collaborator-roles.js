import { tracked } from "@glimmer/tracking";
import { bind } from "discourse/lib/decorators";
import DiscourseURL, { applyQueryParams } from "discourse/lib/url";
import { i18n } from "discourse-i18n";

// "data_explorer.run" → its name in the locale files.
export function permissionLabel(id) {
  const [feature, name] = id.split(".");
  return i18n(`admin.roles.permissions.${feature}.${name}.name`);
}

export function permissionDescription(id) {
  const [feature, name] = id.split(".");
  return i18n(`admin.roles.permissions.${feature}.${name}.description`);
}

// Permissions by feature, in the order the server lists them.
export function permissionsByFeature(permissions) {
  const features = Map.groupBy(permissions, ({ feature }) => feature);
  return [...features].map(([id, list]) => ({
    name: i18n(`admin.roles.features.${id}`),
    permissions: list,
  }));
}

const byName = (a, b) => a.localeCompare(b);
const byTime = (a, b) => new Date(a ?? 0) - new Date(b ?? 0);

export const COMPARE = {
  name: (a, b) => byName(a.name, b.name),
  people: (a, b) => a.user_count - b.user_count || byName(b.name, a.name),
  username: (a, b) => byName(a.user.username, b.user.username),
  last_used: (a, b) =>
    byTime(a.last_used_at, b.last_used_at) ||
    byName(b.user.username, a.user.username),
};

/** A list's sorting by its column headers, kept in the URL. */
export class ListSort {
  @tracked order;
  @tracked asc;

  constructor({ order, asc } = {}, router) {
    this.order = order in COMPARE ? order : null;
    this.asc = asc === true || asc === "true";
    this.router = router;
  }

  @bind
  toggle(order, asc) {
    this.order = order;
    this.asc = Boolean(asc);
    if (this.router.currentURL) {
      DiscourseURL.replaceState(
        applyQueryParams(this.router.currentURL, {
          order,
          asc: asc ? "true" : null,
        })
      );
    }
  }

  @bind
  apply(items) {
    if (!this.order) {
      return items;
    }
    const compare = COMPARE[this.order];
    return items.toSorted((a, b) => (this.asc ? compare(a, b) : compare(b, a)));
  }
}
