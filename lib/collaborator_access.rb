# frozen_string_literal: true

# Spike: what people can do and where each part of it comes from: a built-in
# role, a custom role they have themselves or through a group, or a group that a
# setting or a report names. `people` is for the list of everyone with a role;
# `details` adds the keys and apps that act for one person.
class CollaboratorAccess
  # Who has which roles, read once for all of them.
  def initialize(user = nil)
    assignments =
      user ? CollaboratorRoleAssignment.for_user(user) : CollaboratorRoleAssignment.active
    @assignments =
      assignments.includes(:user, :group, :assigned_by, collaborator_role: :permissions).to_a
    groups =
      CollaboratorRoleAssignment.assignable_groups.where(id: @assignments.filter_map(&:group_id))
    members = GroupUser.where(group_id: groups.select(:id))
    members = members.where(user_id: user.id) if user
    @group_ids =
      members.pluck(:user_id, :group_id).group_by(&:first).transform_values { _1.map(&:last) }
  end

  def user_ids = @assignments.filter_map(&:user_id) | @group_ids.keys

  # Everyone a role is for, counting a group's members.
  def count_by_role
    user_ids.flat_map { |id| assignments_of(id).map(&:collaborator_role_id).uniq }.tally
  end

  def people
    staff = CollaboratorRole::BuiltIn::IDS.flat_map { CollaboratorRole::BuiltIn.users(_1).ids }
    users = User.where(id: user_ids | staff).order(:username_lower).to_a
    usage = CollaboratorPermissionUse.summary(users.map(&:id))
    users.map { person(_1, usage[_1.id] || {}) }
  end

  def details(user)
    usage = CollaboratorPermissionUse.summary([user.id])[user.id] || {}
    person = person(user, usage, groups: true)
    ids = person[:permissions].pluck(:id)
    assignments = assignments_of(user.id).map { assignment_json(_1) }
    if (built_in = person[:built_in])
      assignments.unshift({ role: built_in_json(built_in).slice(:id, :name) })
    end
    person.merge(
      assignments:,
      keys: api_keys(user, ids) + user_api_keys(user) + apps(user, ids) + acting(user),
    )
  end

  def assignment_json(assignment)
    {
      role: {
        id: assignment.collaborator_role_id,
        name: assignment.collaborator_role.name,
      },
      group: assignment.group && { id: assignment.group.id, name: assignment.group.name },
      assigned_by: assignment.assigned_by&.username,
      expires_at: assignment.expires_at,
    }
  end

  def self.permission_json(row)
    permission = CollaboratorPermissions.find(row.permission)
    return if permission.nil?
    scope = permission.scope_of(row)
    targets = permission.targets&.named(permission.targets_of(row)) if scope != "all"
    denied = row.denied_names if scope == permission.scopes.first
    {
      id: row.permission,
      scope:,
      targets: targets&.sort_by { _1[:name].downcase },
      denied: denied.present? ? permission.targets.named(denied).sort_by { _1[:name] } : nil,
      full_trust: permission.full_trust_in?(row),
    }
  end

  private

  def assignments_of(user_id)
    groups = @group_ids[user_id] || []
    @assignments.select { _1.user_id == user_id || (_1.group_id && groups.include?(_1.group_id)) }
  end

  def person(user, usage, groups: false)
    assignments = assignments_of(user.id)
    built_in = CollaboratorRole::BuiltIn.of(user)
    roles = assignments.map(&:collaborator_role).uniq.sort_by { _1.name.downcase }
    roles = roles.map { { id: _1.id, name: _1.name } }
    roles.unshift(built_in_json(built_in)) if built_in
    permissions =
      CollaboratorPermissions.all.filter_map do |permission|
        sources = []
        sources << built_in_json("admin") if user.admin? && permission.admins
        sources.concat(assignments.filter_map { role_source(_1, permission.id) })
        sources.concat(group_sources(user, permission)) if groups
        permission_row(permission.id, sources, usage) if sources.any?
      end
    if built_in == "moderator"
      CollaboratorRole::BuiltIn.moderator_permissions.each do |held|
        next if !held[:enabled]
        permissions << permission_row(held[:id], [built_in_json("moderator")], {})
      end
    end

    {
      user: BasicUserSerializer.new(user, root: false).as_json,
      bot: user.bot?,
      built_in:,
      roles:,
      permissions:,
      last_used_at: usage.values.pluck(:last_used_at).max,
    }
  end

  def built_in_json(id) = { kind: "built_in", id:, name: CollaboratorRole::BuiltIn.name(id) }

  # Only uses of what a custom role gives are counted. The rest have no count,
  # rather than one that says it wasn't used.
  def permission_row(id, granted_by, usage)
    counted = usage.key?(id) || granted_by.any? { _1[:kind] == "role" }
    {
      id:,
      granted_by:,
      last_used_at: usage.dig(id, :last_used_at),
      recent_uses: counted ? usage.dig(id, :recent_uses).to_i : nil,
    }
  end

  # How a role gives a permission: itself, for all records or some, or through
  # another one that includes it.
  def role_source(assignment, id)
    role = assignment.collaborator_role
    rows =
      role.permissions.select do |row|
        row.permission == id || CollaboratorPermissions.find(row.permission)&.implies&.include?(id)
      end
    return if rows.none?
    own = self.class.permission_json(rows.first) if rows.one? && rows.first.permission == id
    {
      kind: "role",
      id: role.id,
      name: role.name,
      via: assignment.group&.name,
      scope: own&.dig(:scope),
      targets: own&.dig(:targets),
      denied: own&.dig(:denied),
    }
  end

  def group_sources(user, permission)
    sources = permission.group_grants&.call(user) || []
    if (setting = permission.group_setting)
      allowed = SiteSetting.public_send("#{setting}_map")
      everyone = allowed & [Group::AUTO_GROUPS[:everyone], Group::AUTO_GROUPS[:logged_in_users]]
      groups = Group.where(id: allowed & user.group_ids | everyone)
      sources += groups.map { { group: _1, setting: } }
    end
    sources.map do |source|
      {
        kind: "group",
        id: source[:group].id,
        name: source[:group].name,
        setting: source[:setting],
        scope: source[:targets] && "some",
        targets: source[:targets],
      }
    end
  end

  # Keys made for this person, and those that can act as anyone.
  def api_keys(user, ids)
    keys = ApiKey.active.where(user_id: [user.id, nil]).includes(:api_key_scopes)
    keys.map do |key|
      scopes = key.api_key_scopes.map { "#{_1.resource}:#{_1.action}" }
      access = key.scope_mode || (scopes.any? ? "granular" : "global")
      {
        kind: key.user_id ? "api_key" : "shared_api_key",
        id: key.id,
        name: key.description,
        last_used_at: key.last_used_at,
        access:,
      }.merge(access == "granular" ? reach(scopes, :for_api_key_scope, ids) : {})
    end
  end

  def user_api_keys(user)
    UserApiKey
      .active
      .where(user_id: user.id)
      .includes(:client, :scopes)
      .map do |key|
        {
          kind: "user_api_key",
          id: key.id,
          name: key.client&.application_name,
          last_used_at: key.last_used_at,
          access: "granular",
          permissions: [],
          other_scopes: key.scopes.map(&:name).sort,
        }
      end
  end

  def apps(user, ids)
    McpOauthAuthorization
      .active
      .where(user_id: user.id)
      .includes(:client, :scope_records)
      .map do |authorization|
        {
          kind: "app",
          id: authorization.id,
          name: authorization.client&.name,
          last_used_at: authorization.access_tokens.maximum(:last_used_at),
          access: "granular",
        }.merge(reach(authorization.scopes, :for_mcp_scope, ids))
      end
  end

  # What scopes let a key or an app use, by the names roles have for it. Having
  # a scope for something the person can't do gives nothing.
  def reach(scopes, finder, ids)
    found = scopes.to_h { [_1, CollaboratorPermissions.public_send(finder, _1)&.id] }
    {
      permissions: found.values.compact.uniq.map { { id: _1, usable: ids.include?(_1) } },
      other_scopes: found.filter_map { |scope, id| scope if id.nil? }.sort,
    }
  end

  def acting(user)
    DiscoursePluginRegistry.acting_sources.flat_map do |source|
      source[:block].call(user).map { _1.merge(kind: source[:kind], access: "acting") }
    end
  end
end
