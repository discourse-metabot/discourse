# frozen_string_literal: true

class CollaboratorRole
  # Spike: Admin and Moderator, described like the roles admins define. What they
  # can do is in the code, except for the options moderators have.
  module BuiltIn
    IDS = %w[admin moderator].freeze

    # Permission ids, whose names are looked up like those of other roles.
    MODERATOR_SETTINGS = {
      "moderators.view_emails" => :moderators_view_emails,
      "moderators.view_ips" => :moderators_view_ips,
      "moderators.view_sso_details" => :moderators_view_sso_details,
      "moderators.change_trust_levels" => :moderators_change_trust_levels,
      "moderators.change_post_ownership" => :moderators_change_post_ownership,
      "moderators.manage_categories" => :moderators_manage_categories,
      "moderators.manage_groups" => :moderators_manage_groups,
    }.freeze

    # Admins who are moderators too are only listed as admins.
    def self.users(id)
      users = User.where(id => true).where.not(id: Discourse::SYSTEM_USER_ID)
      id == "moderator" ? users.where(admin: false) : users
    end

    def self.of(user)
      return "admin" if user.admin?
      "moderator" if user.moderator?
    end

    def self.name(id) = I18n.t("collaborator_roles.built_in.#{id}.name")

    def self.moderator_permissions
      MODERATOR_SETTINGS.map do |id, setting|
        { id:, setting:, enabled: SiteSetting.public_send(setting) }
      end
    end

    def self.as_json(id)
      held = id == "moderator" ? moderator_permissions.select { _1[:enabled] } : []
      {
        id:,
        built_in: true,
        name: name(id),
        description: I18n.t("collaborator_roles.built_in.#{id}.description"),
        permissions: held.map { { id: _1[:id] } },
        user_count: users(id).count,
      }
    end
  end
end
