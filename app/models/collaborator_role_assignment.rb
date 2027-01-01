# frozen_string_literal: true

# Spike: who has a role, and until when: a person, a bot, or everyone in a group.
class CollaboratorRoleAssignment < ActiveRecord::Base
  TIMEFRAMES = BotRoleGrant::TIMEFRAMES - %w[custom]

  belongs_to :collaborator_role
  belongs_to :user, optional: true
  belongs_to :group, optional: true
  belongs_to :assigned_by, class_name: "User", optional: true

  validates :user_id, uniqueness: { scope: :collaborator_role_id }, allow_nil: true
  validates :group_id, uniqueness: { scope: :collaborator_role_id }, allow_nil: true
  validate { errors.add(:base, :invalid) if [user_id, group_id].compact.size != 1 }

  scope :active, -> { where("expires_at IS NULL OR expires_at > ?", Time.zone.now) }
  scope :expired, -> { where(expires_at: ..Time.zone.now) }

  # A group anyone can join would give its role to anyone.
  def self.assignable_groups = Group.where(automatic: false, public_admission: false)

  def self.for_user(user)
    groups = assignable_groups.joins(:group_users).where(group_users: { user_id: user.id })
    active.where(user_id: user.id).or(active.where(group_id: groups.select(:id)))
  end

  def name = user&.username || group&.name
end
