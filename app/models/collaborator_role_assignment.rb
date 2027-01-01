# frozen_string_literal: true

# Spike: who has a role, and until when: a person or a bot.
class CollaboratorRoleAssignment < ActiveRecord::Base
  TIMEFRAMES = BotRoleGrant::TIMEFRAMES - %w[custom]

  belongs_to :collaborator_role
  belongs_to :user
  belongs_to :assigned_by, class_name: "User", optional: true

  validates :user_id, uniqueness: { scope: :collaborator_role_id }

  scope :active, -> { where("expires_at IS NULL OR expires_at > ?", Time.zone.now) }
  scope :expired, -> { where(expires_at: ..Time.zone.now) }
end
