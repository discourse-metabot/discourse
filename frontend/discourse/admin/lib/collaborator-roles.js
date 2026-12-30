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

// "Run reports (2 selected)"
export function rolePermissionLabel({ id, targets }) {
  const label = permissionLabel(id);
  return targets
    ? `${label} (${i18n("admin.roles.limited", { count: targets.length })})`
    : label;
}
