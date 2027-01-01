# frozen_string_literal: true

# Spike: roles, who has them, and how they're used. Only admins: someone who
# could edit roles could give themselves any of them.
class Admin::CollaboratorRolesController < Admin::AdminController
  MAX_TARGETS = 30

  def index
    access = CollaboratorAccess.new
    counts = access.count_by_role
    roles = CollaboratorRole.includes(:permissions).order("lower(name)").to_a

    render json: {
             permissions: CollaboratorPermissions.all.map(&:as_json),
             moderator_permissions: CollaboratorRole::BuiltIn.moderator_permissions,
             roles:
               CollaboratorRole::BuiltIn::IDS.map { CollaboratorRole::BuiltIn.as_json(_1) } +
                 roles.map { role_json(_1, counts) },
             collaborators: access.people,
           }
  end

  # Everything one person can do, whether or not they have a role.
  def person
    user = User.find_by_username(params[:username])
    raise Discourse::NotFound if user.nil? || user.is_system_user?
    render json: { person: CollaboratorAccess.new(user).details(user) }
  end

  # The people, bots and groups a role was given to. Admins and moderators are
  # managed on their own pages.
  def assignments
    if CollaboratorRole::BuiltIn::IDS.include?(params[:id])
      users = CollaboratorRole::BuiltIn.users(params[:id]).order(:username_lower)
      return render json: { assignments: users.map { { user: user_json(_1), bot: _1.bot? } } }
    end

    role = CollaboratorRole.find_by(id: params[:id])
    raise Discourse::NotFound if role.nil?
    assignments = role.active_assignments.includes(:user, group: :group_users).to_a
    render json: {
             assignments:
               assignments
                 .sort_by { [_1.group ? 0 : 1, _1.name.downcase] }
                 .map do |assignment|
                   {
                     user: assignment.user && user_json(assignment.user),
                     bot: assignment.user&.bot?,
                     group: assignment.group && group_json(assignment.group),
                     expires_at: assignment.expires_at,
                   }
                 end,
           }
  end

  # People, bots and groups a role can go to.
  def assignees
    term = params[:term].to_s.strip.downcase
    like = "#{User.sanitize_sql_like(term)}%"
    groups = CollaboratorRoleAssignment.assignable_groups.where("lower(name) LIKE ?", like)
    users =
      User
        .where(active: true, staged: false)
        .where.not(id: Discourse::SYSTEM_USER_ID)
        .where("username_lower LIKE :like OR lower(name) LIKE :like", like:)
        .order(Arel.sql("last_seen_at DESC NULLS LAST"))
    render json: {
             assignees:
               groups.order(:name).limit(5).map { { id: _1.name, name: _1.name, kind: "group" } } +
                 users
                   .limit(15)
                   .map do |user|
                     { id: user.username, name: user.username, kind: user.bot? ? "bot" : "user" }
                   end,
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
      on_failed_policy(:all_found) do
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
    options =
      permission.custom_scopes? ? { scope: params[:scope], deny: params[:list] == "deny" } : {}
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
        permissions: [:id, :scope, { target_ids: [], denied_ids: [] }],
      )
    permitted.to_h.deep_symbolize_keys
  end

  def role_json(role, counts)
    {
      id: role.id,
      name: role.name,
      description: role.description,
      permissions: role.permissions.filter_map { CollaboratorAccess.permission_json(_1) },
      user_count: counts[role.id].to_i,
    }
  end

  def user_json(user) = serialize_data(user, BasicUserSerializer, root: false)

  def group_json(group)
    { id: group.id, name: group.name, user_count: group.user_count }
  end
end
