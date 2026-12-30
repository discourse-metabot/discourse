# frozen_string_literal: true

# Spike: serves the admin app to people who aren't staff but whose roles give
# them some of its pages. Each page's data checks their permissions itself.
class Admin::CollaboratorsController < ApplicationController
  requires_login
  before_action :ensure_collaborator
  include AdminNavigationPreload

  def index
    render body: nil
  end

  def registry
    render json: AdminFeatureData.as_json(guardian)
  end

  # A plugin's page needs its name and routes. Only plugins with something the
  # user's roles delegate have pages for them.
  def plugins
    plugins = Discourse.plugins_sorted_by_name(enabled_only: true)
    plugins = plugins.select { delegated_plugins.include?(_1.name) }
    render_serialized(plugins, AdminPluginSerializer, root: "plugins")
  end

  def plugin
    plugin = Discourse.plugins_by_name[params[:plugin_id]]
    raise Discourse::NotFound if !plugin&.visible? || delegated_plugins.exclude?(plugin.name)
    render_serialized(plugin, AdminPluginSerializer, root: nil)
  end

  private

  def ensure_collaborator
    raise Discourse::InvalidAccess if !guardian.is_collaborator?
  end

  def delegated_plugins
    @delegated_plugins ||=
      AdminFeatureData.as_json(guardian)["adminIa"]["features"].filter_map { _1["item"]["plugin"] }
  end
end
