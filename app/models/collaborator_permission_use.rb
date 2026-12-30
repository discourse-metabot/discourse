# frozen_string_literal: true

# Spike: how often each person used what their roles let them do, a row per day.
class CollaboratorPermissionUse < ActiveRecord::Base
  RECENT_PERIOD = 30.days

  belongs_to :user

  def self.log(user, permission)
    DB.exec(<<~SQL, user_id: user.id, permission:, now: Time.zone.now, today: Date.current)
      INSERT INTO collaborator_permission_uses (user_id, permission, used_on, uses, last_used_at)
      VALUES (:user_id, :permission, :today, 1, :now)
      ON CONFLICT (user_id, permission, used_on)
      DO UPDATE SET uses = collaborator_permission_uses.uses + 1, last_used_at = :now
    SQL
  end

  # { user_id => { permission => { last_used_at:, recent_uses: } } }
  def self.summary(user_ids)
    where(user_id: user_ids)
      .group(:user_id, :permission)
      .pluck(
        :user_id,
        :permission,
        Arel.sql("MAX(last_used_at)"),
        Arel.sql(
          sanitize_sql_array(
            ["COALESCE(SUM(uses) FILTER (WHERE used_on > ?), 0)", RECENT_PERIOD.ago.to_date],
          ),
        ),
      )
      .each_with_object({}) do |(user_id, permission, last_used_at, recent_uses), summary|
        (summary[user_id] ||= {})[permission] = { last_used_at:, recent_uses: recent_uses.to_i }
      end
  end
end
