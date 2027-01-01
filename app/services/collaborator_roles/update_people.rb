# frozen_string_literal: true

# Gives people and bots a role, or takes it away from them.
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
    User.where(username_lower: normalized(params.add)).where.not(id: Discourse::SYSTEM_USER_ID).to_a
  end

  def all_found(params:, added:)
    added.size == normalized(params.add).size
  end

  def remove_people(role:, params:)
    context[:before] = role.log_details
    names = normalized(params.remove)
    role.assignments.where(user_id: User.where(username_lower: names).select(:id)).delete_all
  end

  # Someone who already has the role gets the new end date.
  def add_people(role:, added:, params:, guardian:)
    expires_at = BotRoleGrant.deadline(params.timeframe, nil)
    added.each do |user|
      role.assignments.find_or_initialize_by(user:).update!(assigned_by: guardian.user, expires_at:)
    end
  end

  def log(role:, guardian:)
    role.log_change(guardian.user, context[:before])
  end

  def normalized(names)
    names.map { User.normalize_username(_1) }.uniq
  end
end
