# frozen_string_literal: true

# Spike: what admins can delegate with roles (CollaboratorRole). Plugins add
# theirs with Plugin::Instance#register_collaborator_permission; those of a
# plugin that's off neither show nor grant anything.
#
# Names and descriptions are looked up by id:
# `admin_js.admin.roles.permissions.<feature>.<name>.{name,description}`.
module CollaboratorPermissions
  # `targets` answers `search(term)` and `named(ids)`, both returning
  # `[{ id:, name: }]`, for permissions that can be limited to some records.
  # `full_trust` marks one that can be used to reach the whole site.
  Permission =
    Data.define(:id, :full_trust, :implies, :targets) do
      def initialize(id:, full_trust: false, implies: [], targets: nil) = super

      def feature = id.split(".").first

      def as_json(*) = { id:, feature:, full_trust:, implies:, scopable: targets.present? }
    end

  def self.all
    DiscoursePluginRegistry.collaborator_permissions
  end

  def self.find(id)
    all.find { _1.id == id }
  end

  # Those some admin page is for (`permissions` on a tab in an
  # admin_features.yml). The rest act on the site itself, such as events.create.
  def self.with_admin_pages
    plugins = Discourse.plugins.map(&:admin_features)
    tabs = plugins.flat_map { |p| (p[:features] || []).flat_map { _1[:tabs] || [] } }
    tabs += plugins.flat_map { |p| (p[:tabs] || []).map { _1[:tab] } }
    tabs += AdminFeatures.core_json["features"].flat_map { _1["tabs"] || [] }.map(&:symbolize_keys)
    tabs.flat_map { _1[:permissions] || [] }.uniq
  end

  # What one user's roles add up to. A permission maps to the ids it covers,
  # or :all.
  class Grants
    def initialize(user)
      rows =
        CollaboratorRolePermission
          .joins(collaborator_role: :assignments)
          .where(collaborator_role_assignments: { user_id: user.id })
          .pluck(:permission, :target_ids)

      @grants = {}
      rows.each do |id, target_ids|
        permission = CollaboratorPermissions.find(id)
        next if permission.nil?
        add(id, permission.targets && target_ids ? target_ids : :all)
        permission.implies.each { add(_1, :all) }
      end
    end

    def ids = @grants.keys

    def allow?(id, target = nil)
      covered = @grants[id]
      return false if covered.nil?
      covered == :all || (target ? covered.include?(target.id) : covered.any?)
    end

    # The ids a permission covers, or nil for no limit.
    def target_ids(id)
      covered = @grants.fetch(id, [])
      covered unless covered == :all
    end

    private

    def add(id, covered)
      @grants[id] = covered == :all || @grants[id] == :all ? :all : (@grants[id] || []) | covered
    end
  end
end
