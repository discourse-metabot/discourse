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
  # `scopes` are the limits to choose from, the default first: "all", "some"
  # (only the targets), or one of the permission's own that `targets` knows.
  # `full_trust` marks one that can be used to reach the whole site; `targets`
  # can tell for each role with `full_trust?(scope, ids)`.
  #
  # A permission is the one name for something that can also be had, or
  # narrowed, in other ways:
  # - `group_setting`, a setting whose groups have it
  # - `group_grants`, given a user, `[{ group:, targets: }]` for what groups give
  #   them some other way
  # - `admins`, whether being an admin is enough
  # - `api_key_scopes` ("resource:action") and `mcp_scopes`, which let a key or
  #   an app use it
  Permission =
    Data.define(
      :id,
      :full_trust,
      :implies,
      :targets,
      :scopes,
      :group_setting,
      :group_grants,
      :admins,
      :api_key_scopes,
      :mcp_scopes,
    ) do
      def initialize(
        id:,
        full_trust: false,
        implies: [],
        targets: nil,
        scopes: %w[all some],
        group_setting: nil,
        group_grants: nil,
        admins: true,
        api_key_scopes: [],
        mcp_scopes: []
      ) = super

      def feature = id.split(".").first

      def custom_scopes? = (scopes - %w[all some]).any?

      # The scope of a role's row, whose target_ids alone tell "all" from "some".
      def scope_of(row)
        return "all" if targets.nil?
        return row.scope || scopes.first if custom_scopes?
        row.target_ids ? "some" : "all"
      end

      def targets_of(row) = (custom_scopes? ? row.target_names : row.target_ids) || []

      def full_trust_in?(row)
        return full_trust if !targets.respond_to?(:full_trust?)
        targets.full_trust?(scope_of(row), targets_of(row))
      end

      def as_json(*)
        {
          id:,
          feature:,
          full_trust:,
          implies:,
          scopable: targets.present?,
          scopes:,
          deniable: custom_scopes?,
        }
      end
    end

  def self.all
    DiscoursePluginRegistry.collaborator_permissions
  end

  def self.find(id)
    all.find { _1.id == id }
  end

  def self.for_api_key_scope(scope) = all.find { _1.api_key_scopes.include?(scope) }

  def self.for_mcp_scope(scope) = all.find { _1.mcp_scopes.include?(scope) }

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
        CollaboratorRolePermission.where(
          collaborator_role_id:
            CollaboratorRoleAssignment.active.where(user:).select(:collaborator_role_id),
        ).to_a

      @grants = {}
      @limits = {}
      rows.each do |row|
        id = row.permission
        permission = CollaboratorPermissions.find(id)
        next if permission.nil?
        scope = permission.scope_of(row)
        targets = permission.targets_of(row)
        (@limits[id] ||= []) << { scope:, targets:, denied: row.denied_names || [] }
        # What a permission's own scopes cover is for its `targets` to say.
        add(id, scope == "some" && !permission.custom_scopes? ? targets : :all)
      end
      @direct = @grants.dup
      @limits.each_key { |id| CollaboratorPermissions.find(id).implies.each { add(_1, :all) } }
    end

    def ids = @grants.keys

    def allow?(id, target = nil)
      covered = @grants[id]
      return false if covered.nil?
      covered == :all || (target ? covered.include?(target.id) : covered.any?)
    end

    # Not counting what comes with another permission.
    def allow_directly?(id, target)
      covered = @direct[id]
      covered == :all || !!covered&.include?(target.id)
    end

    # The scope and targets of each role that has the permission, or nil when
    # one of them has it for everything.
    def limits(id)
      limits = @limits[id] || []
      limits if limits.none? { _1[:scope] == "all" }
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
