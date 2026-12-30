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
             roles: roles.map { role_json(_1, usage) },
             collaborators: users.map { collaborator_json(_1, roles, usage) },
           }
  end

  def create
    save(params: role_params)
  end

  def update
    save(params: role_params.merge(id: params[:id]))
  end

  def destroy
    role = CollaboratorRole.includes(:users).find_by(id: params[:id])
    raise Discourse::NotFound if role.nil?

    CollaboratorRole.transaction do
      people = role.users.map(&:username)
      role.destroy!
      StaffActionLogger.new(current_user).log_custom(
        "delete_collaborator_role",
        subject: role.name,
        previous_value: { name: role.name, people: }.to_json,
      )
    end
    render json: success_json
  end

  # The records a permission can be limited to.
  def targets
    targets = CollaboratorPermissions.find(params.require(:permission))&.targets
    raise Discourse::NotFound if targets.nil?
    render json: { targets: targets.search(params[:term].to_s.strip).first(MAX_TARGETS) }
  end

  private

  def save(params:)
    CollaboratorRoles::Save.call(service_params.merge(params:)) do
      on_success { |role:| render json: { role: { id: role.id, name: role.name } } }
      on_failed_contract { |contract| render_json_error(contract) }
      on_failed_policy(:current_user_is_admin) { raise Discourse::InvalidAccess }
      on_failed_policy(:all_users_found) do
        render_json_error(I18n.t("collaborator_roles.errors.unknown_people"))
      end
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
        usernames: [],
        permissions: [:id, { target_ids: [] }],
      )
    permitted.to_h.deep_symbolize_keys
  end

  def role_json(role, usage)
    permissions = role.permissions.map(&:permission)
    {
      id: role.id,
      name: role.name,
      description: role.description,
      permissions: role.permissions.filter_map { permission_json(_1) },
      users: serialize_data(role.users.sort_by(&:username_lower), BasicUserSerializer),
      last_used_at:
        role
          .users
          .flat_map { (usage[_1.id] || {}).slice(*permissions).values }
          .pluck(:last_used_at)
          .max,
    }
  end

  def permission_json(row)
    permission = CollaboratorPermissions.find(row.permission)
    return if permission.nil?
    limited = permission.targets && row.target_ids
    { id: row.permission, targets: limited && permission.targets.named(row.target_ids) }
  end

  def collaborator_json(user, roles, usage)
    own = roles.select { _1.users.include?(user) }
    granted = own.flat_map { |role| role.permissions.map(&:permission) }
    granted =
      CollaboratorPermissions
        .all
        .select { |permission| granted.include?(permission.id) }
        .flat_map { [_1.id, *_1.implies] }
        .uniq
    used = usage[user.id] || {}
    {
      user: serialize_data(user, BasicUserSerializer, root: false),
      staff: user.staff?,
      roles: own.map { { id: _1.id, name: _1.name } },
      permissions:
        granted.map do |id|
          {
            id:,
            last_used_at: used.dig(id, :last_used_at),
            recent_uses: used.dig(id, :recent_uses).to_i,
          }
        end,
      last_used_at: used.values.pluck(:last_used_at).max,
    }
  end
end
