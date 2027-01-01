# frozen_string_literal: true

# Spike: the tables and columns that hold secrets, sign-in data, or email and
# IP addresses. Someone whose role lets them query the database reads these only
# when the role names them; everything else is open unless the role denies it.
#
# Plugins add theirs with Plugin::Instance#register_privileged_table. They stay
# listed while the plugin is off, since its tables are still there.
module PrivilegedData
  TABLES = %w[
    api_key_scopes
    api_keys
    drafts
    email_change_requests
    email_login_codes
    email_logs
    email_tokens
    incoming_emails
    invites
    mcp_audit_logs
    mcp_oauth_access_tokens
    mcp_oauth_authorization_codes
    mcp_oauth_authorizations
    mcp_oauth_clients
    mcp_oauth_refresh_tokens
    message_bus
    oauth2_user_infos
    plugin_store_rows
    post_reply_keys
    push_subscriptions
    redelivering_webhook_events
    retired_user_auth_tokens
    screened_emails
    screened_ip_addresses
    single_sign_on_records
    site_setting_localizations
    site_settings
    skipped_email_logs
    theme_settings
    unsubscribe_keys
    user_api_key_clients
    user_api_keys
    user_associated_accounts
    user_auth_token_logs
    user_auth_tokens
    user_emails
    user_exports
    user_histories
    user_ip_address_histories
    user_open_ids
    user_passwords
    user_second_factors
    user_security_keys
    web_hook_events
    web_hooks
  ].freeze

  COLUMNS = {
    "browser_pageview_events" => %w[ip_address],
    "browser_pageview_events_backup" => %w[ip_address],
    "categories" => %w[email_in],
    "dsa_notices" => %w[email],
    "groups" => %w[incoming_email email_username email_password],
    "incoming_links" => %w[ip_address],
    "posts" => %w[raw_email],
    "remote_themes" => %w[private_key],
    "screened_urls" => %w[ip_address],
    "search_logs" => %w[ip_address],
    "topic_link_clicks" => %w[ip_address],
    "topic_views" => %w[ip_address],
    "user_profile_views" => %w[ip_address],
    "users" => %w[ip_address registration_ip_address],
  }.freeze

  def self.table?(table)
    TABLES.include?(table) || registered.any? { |t, columns| t == table && columns.nil? }
  end

  # Those of a table that isn't privileged as a whole.
  def self.columns(table)
    COLUMNS.fetch(table, []) | registered.flat_map { |t, columns| t == table ? columns.to_a : [] }
  end

  def self.tables = TABLES | registered.filter_map { |table, columns| table if columns.nil? }

  def self.tables_with_columns
    COLUMNS.keys | registered.filter_map { |table, columns| table if columns }
  end

  # "table" or "table.column".
  def self.include?(name)
    table, column = name.split(".", 2)
    table?(table) || (column.present? && columns(table).include?(column))
  end

  def self.registered = DiscoursePluginRegistry.privileged_tables
  private_class_method :registered
end
