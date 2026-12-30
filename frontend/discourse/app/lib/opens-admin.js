// Staff, and people whose roles give them some of the admin's pages. What they
// see there is the navigation map the server resolves for them.
export function opensAdmin(user) {
  return Boolean(user?.staff || user?.opens_admin);
}

export function hasCollaboratorPermission(user, permission) {
  return Boolean(user?.collaborator_permissions?.includes(permission));
}
