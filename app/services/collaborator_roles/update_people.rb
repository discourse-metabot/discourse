# frozen_string_literal: true

# Gives people a role, or takes it away from them.
class CollaboratorRoles::UpdatePeople
  include Service::Base

  params do
    attribute :id, :integer
    attribute :add, :array, default: -> { [] }
    attribute :remove, :array, default: -> { [] }

    validates :id, presence: true
    validates :add, :remove, length: { maximum: 500 }
  end

  policy :current_user_is_admin
  model :role
  model :added_users, optional: true
  policy :all_users_found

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

  def fetch_added_users(params:)
    User.human_users.where(username_lower: normalized(params.add)).to_a
  end

  def all_users_found(params:, added_users:)
    added_users.size == normalized(params.add).size
  end

  def remove_people(role:, params:)
    context[:before] = role.log_details
    role
      .assignments
      .where(user_id: User.where(username_lower: normalized(params.remove)).select(:id))
      .delete_all
  end

  def add_people(role:, added_users:, guardian:)
    existing = role.assignments.pluck(:user_id)
    added_users
      .to_a
      .reject { existing.include?(_1.id) }
      .each { role.assignments.create!(user: _1, assigned_by: guardian.user) }
  end

  def log(role:, guardian:)
    role.log_change(guardian.user, context[:before])
  end

  def normalized(usernames)
    usernames.map { User.normalize_username(_1) }.uniq
  end
end
