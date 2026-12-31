# frozen_string_literal: true

# Spike: roles, who has them, and how they're used. Only admins: someone who
# could edit roles could give themselves any of them.
class Admin::CollaboratorRolesController < Admin::AdminController
  MAX_TARGETS = 30

  def index
    roles = CollaboratorRole.includes(:permissions, :users).order("lower(name)").to_a
    users = roles.flat_map(&:users).uniq.sort_by(&:username_lower)
    usage = CollaboratorPermissionUse.summary(users.map(&:id))

    render json: {
             permissions: CollaboratorPermissions.all.map(&:as_json),
             roles: roles.map { role_json(_1) },
             collaborators: users.map { collaborator_json(_1, roles, usage) },
           }
  end

  def create
    save(params: role_params)
  end

  def update
    save(params: role_params.merge(id: params[:id]))
  end

  def people
    CollaboratorRoles::UpdatePeople.call(service_params) do
      on_success { render json: success_json }
      on_failed_contract { |contract| render_json_error(contract) }
      on_failed_policy(:current_user_is_admin) { raise Discourse::InvalidAccess }
      on_failed_policy(:all_users_found) do
        render_json_error(I18n.t("collaborator_roles.errors.unknown_people"))
      end
      on_model_not_found(:role) { raise Discourse::NotFound }
      on_failure { render json: failed_json, status: :unprocessable_entity }
    end
  end

  def destroy
    role = CollaboratorRole.includes(:users).find_by(id: params[:id])
    raise Discourse::NotFound if role.nil?

    CollaboratorRole.transaction do
      previous = role.log_details
      role.destroy!
      StaffActionLogger.new(current_user).log_custom(
        "delete_collaborator_role",
        subject: role.name,
        previous_value: previous.to_json,
      )
    end
    render json: success_json
  end

  # The records a permission can be limited to.
  def targets
    permission = CollaboratorPermissions.find(params.require(:permission))
    raise Discourse::NotFound if permission&.targets.nil?
    options = permission.custom_scopes? ? { scope: params[:scope] } : {}
    found = permission.targets.search(params[:term].to_s.strip, **options)
    render json: { targets: found.first(permission.custom_scopes? ? found.size : MAX_TARGETS) }
  end

  private

  def save(params:)
    CollaboratorRoles::Save.call(service_params.merge(params:)) do
      on_success { |role:| render json: { role: { id: role.id, name: role.name } } }
      on_failed_contract { |contract| render_json_error(contract) }
      on_failed_policy(:current_user_is_admin) { raise Discourse::InvalidAccess }
      on_failed_policy(:permissions_known) { raise Discourse::InvalidParameters.new(:permissions) }
      on_model_not_found(:role) { raise Discourse::NotFound }
      on_model_errors(:role) { |role| render_json_error(role) }
      on_failure { render json: failed_json, status: :unprocessable_entity }
    end
  end

  def role_params
    permitted =
      params.require(:role).permit(
        :name,
        :description,
        permissions: [:id, :scope, { target_ids: [] }],
      )
    permitted.to_h.deep_symbolize_keys
  end

  def role_json(role)
    {
      id: role.id,
      name: role.name,
      description: role.description,
      permissions: role.permissions.filter_map { permission_json(_1) },
      user_count: role.users.size,
    }
  end

  def permission_json(row)
    permission = CollaboratorPermissions.find(row.permission)
    return if permission.nil?
    scope = permission.scope_of(row)
    targets = permission.targets&.named(permission.targets_of(row)) if scope != "all"
    {
      id: row.permission,
      scope:,
      targets: targets&.sort_by { _1[:name].downcase },
      full_trust: permission.full_trust_in?(row),
    }
  end

  def collaborator_json(user, roles, usage)
    own = roles.select { _1.users.include?(user) }
    used = usage[user.id] || {}
    {
      user: serialize_data(user, BasicUserSerializer, root: false),
      staff: user.staff?,
      roles: own.map { { id: _1.id, name: _1.name } },
      permissions:
        CollaboratorPermissions.all.filter_map do |permission|
          id = permission.id
          granted_by = own.filter_map { granted_by_json(_1, id) }
          next if granted_by.none?
          {
            id:,
            granted_by:,
            last_used_at: used.dig(id, :last_used_at),
            recent_uses: used.dig(id, :recent_uses).to_i,
          }
        end,
      last_used_at: used.values.pluck(:last_used_at).max,
    }
  end

  # How a role gives a permission: itself, for all records or some, or through
  # another one that includes it.
  def granted_by_json(role, id)
    rows =
      role.permissions.select do |row|
        row.permission == id || CollaboratorPermissions.find(row.permission)&.implies&.include?(id)
      end
    return if rows.none?
    own_row = rows.first if rows.one? && rows.first.permission == id
    own = own_row && permission_json(own_row)
    { id: role.id, name: role.name, scope: own&.dig(:scope), targets: own&.dig(:targets) }
  end
end
