# frozen_string_literal: true

# Gives people, bots and groups a role, or takes it away from them. Both are
# named the same way, as a username can't also be a group's name.
class CollaboratorRoles::UpdatePeople
  include Service::Base

  params do
    attribute :id, :integer
    attribute :add, :array, default: -> { [] }
    attribute :remove, :array, default: -> { [] }
    attribute :timeframe, :string, default: "forever"

    validates :id, presence: true
    validates :add, :remove, length: { maximum: 500 }
    validates :timeframe, inclusion: { in: CollaboratorRoleAssignment::TIMEFRAMES }
  end

  policy :current_user_is_admin
  model :role
  model :added, optional: true
  policy :all_found

  transaction do
    step :remove_people
    step :add_people
    step :log
  end

  private

  def current_user_is_admin(guardian:)
    guardian.is_admin?
  end

  def fetch_role(params:)
    CollaboratorRole.find_by(id: params.id)
  end

  def fetch_added(params:)
    names = normalized(params.add)
    users = User.where(username_lower: names).where.not(id: Discourse::SYSTEM_USER_ID)
    groups = CollaboratorRoleAssignment.assignable_groups.where("lower(name) IN (?)", names)
    users.to_a + groups.to_a
  end

  def all_found(params:, added:)
    added.size == normalized(params.add).size
  end

  def remove_people(role:, params:)
    context[:before] = role.log_details
    names = normalized(params.remove)
    role
      .assignments
      .where(user_id: User.where(username_lower: names).select(:id))
      .or(role.assignments.where(group_id: Group.where("lower(name) IN (?)", names).select(:id)))
      .delete_all
  end

  # Someone who already has the role gets the new end date.
  def add_people(role:, added:, params:, guardian:)
    expires_at = BotRoleGrant.deadline(params.timeframe, nil)
    added.each do |who|
      key = who.is_a?(Group) ? { group_id: who.id } : { user_id: who.id }
      role.assignments.find_or_initialize_by(key).update!(assigned_by: guardian.user, expires_at:)
    end
  end

  def log(role:, guardian:)
    role.log_change(guardian.user, context[:before])
  end

  def normalized(names)
    names.map { User.normalize_username(_1) }.uniq
  end
end
