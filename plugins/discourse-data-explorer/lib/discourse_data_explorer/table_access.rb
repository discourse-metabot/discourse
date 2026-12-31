# frozen_string_literal: true

module DiscourseDataExplorer
  # Spike: the tables and columns someone's reports can read when a role lets
  # them build reports without the whole database.
  #
  # PostgreSQL itself says what a query reads: the query becomes the body of a
  # function that is never called and is rolled back, and its stored parse tree
  # lists every table, column and function, whatever the SQL looks like.
  # What isn't recognised is refused.
  class TableAccess
    PERMISSION = "data_explorer.manage"
    STANDARD = "standard"

    # Off unless a role names them: secrets, sign-in data, email addresses, and
    # stores of anything.
    OFF_BY_DEFAULT = %w[
      ai_api_audit_logs
      ai_mcp_oauth_tokens
      ai_mcp_servers
      ai_secrets
      ai_tool_secret_bindings
      api_key_scopes
      api_keys
      discourse_automation_fields
      discourse_workflows_credentials
      discourse_workflows_execution_data
      discourse_workflows_executions
      discourse_workflows_variables
      drafts
      email_change_requests
      email_login_codes
      email_logs
      email_tokens
      incoming_chat_webhooks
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
    ].to_set.freeze

    # Columns with these names stay hidden in the tables that are on, so a
    # plugin's own secrets are covered too.
    SENSITIVE_COLUMN =
      /
        (\A|_)(
          secret | password | credentials | api_key | private_key | access_token | refresh_token |
          auth_token | email_token | resume_token | schedule_token | key_hash | token_hash |
          code_hash | share_key | invite_key | reply_key | bounce_key | ip_address | client_ip
        )\z
        | \A(token | email | raw_email | email_in | email_username | incoming_email)\z
      /x
    TEXT_TYPES = ["character varying", "text", "json", "jsonb", "bytea", "inet", "uuid"].freeze

    VOLATILE_FUNCTIONS = %w[
      clock_timestamp
      gen_random_uuid
      random
      random_normal
      timeofday
      uuidv4
      uuidv7
    ].freeze
    # Stable functions of PostgreSQL that read tables, settings or the server's
    # state by name.
    READING_FUNCTIONS =
      /\Apg_|_to_xml|\Acurrent_setting\z|_privilege\z|_description\z|\Ainet_|\Arow_security/
    HARMLESS_PG_FUNCTIONS = %w[pg_typeof pg_column_size pg_size_pretty].freeze
    EXTENSIONS = %w[hstore pg_trgm unaccent vector].freeze

    class << self
      # nil when nothing limits what the user's own SQL reads, or they have none.
      def for(guardian)
        return if guardian.is_admin? || !guardian.can_manage_queries?
        limits = guardian.user.collaborator_grants.limits(PERMISSION)
        limits && new(limits)
      end

      # nil when `guardian` can have the results of this query whatever it
      # reads, as with a report shared with them.
      def for_running(guardian, query)
        access = self.for(guardian)
        return if access.nil?
        return if query.id.present? && guardian.report_shared_with_me?(query)
        access
      end

      # Every table and view, with its columns.
      def columns_by_table
        DataExplorer.schema.compact.transform_values { |columns| columns.pluck("column_name") }
      end

      def sensitive_columns(table)
        (DataExplorer.schema[table] || []).filter_map do |column|
          name = column["column_name"]
          type = column["data_type"].sub(/\Avarchar.*/, "character varying")
          if column["sensitive"] || (TEXT_TYPES.include?(type) && SENSITIVE_COLUMN.match?(name))
            name
          end
        end
      end

      # Whether a role with these tables has to be trusted like an admin.
      def full_trust?(scope, names)
        scope == "all" || Array(names).any? { OFF_BY_DEFAULT.include?(_1) }
      end

      # What a role can name (CollaboratorPermissions).
      def search(term, scope: nil)
        names = columns_by_table.keys.sort
        names.select! { OFF_BY_DEFAULT.include?(_1) } if scope == STANDARD
        names.select! { _1.include?(term.downcase) } if term.present?
        named(names)
      end

      def named(names)
        names.map { { id: _1, name: _1, sensitive: OFF_BY_DEFAULT.include?(_1) } }
      end
    end

    # `limits` are the user's roles: the scope of each and the tables it names.
    def initialize(limits)
      @tables =
        limits
          .flat_map do |limit|
            next limit[:targets] if limit[:scope] == "some"
            self.class.columns_by_table.keys.reject { OFF_BY_DEFAULT.include?(_1) } +
              limit[:targets]
          end
          .to_set
    end

    def table?(name) = @tables.include?(name)

    # Naming a table that's off is choosing to show what's in it.
    def hidden_columns(table)
      OFF_BY_DEFAULT.include?(table) ? [] : self.class.sensitive_columns(table)
    end

    def schema
      DataExplorer
        .schema
        .select { |table, columns| columns && table?(table) }
        .to_h do |table, columns|
          hidden = hidden_columns(table)
          [table, columns.reject { hidden.include?(_1["column_name"]) }]
        end
    end

    # Raises ValidationError unless everything `sql` reads is allowed. `sql` is
    # exactly what will run, in the same transaction.
    def check!(sql, binds = [])
      reads = reads_of(sql, binds)

      tables = reads[:relations].filter_map { |r| r.name if !r.public || !table?(r.name) }
      refuse(:tables_off_limits, tables) if tables.any?

      columns =
        reads[:columns].filter_map do |c|
          "#{c.table}.#{c.name}" if hidden_columns(c.table).include?(c.name)
        end
      refuse(:columns_off_limits, columns) if columns.any?

      # `SELECT u FROM users u` has every column without naming one.
      if reads[:whole_rows]
        tables = reads[:relations].map(&:name).select { hidden_columns(_1).any? }
        refuse(:whole_rows_off_limits, tables) if tables.any?
      end

      functions = reads[:functions].reject { function_allowed?(_1) }.map(&:name)
      refuse(:functions_off_limits, functions) if functions.any?
    end

    private

    def refuse(error, names)
      raise ValidationError.new(
              I18n.t("discourse_data_explorer.errors.#{error}", names: names.uniq.sort.join(", ")),
            )
    end

    def function_allowed?(function)
      return EXTENSIONS.include?(function.extension) if !function.builtin
      return VOLATILE_FUNCTIONS.include?(function.name) if function.volatility == "v"
      return true if HARMLESS_PG_FUNCTIONS.include?(function.name)
      !READING_FUNCTIONS.match?(function.name)
    end

    def reads_of(sql, binds)
      reads = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        connection = ActiveRecord::Base.connection.raw_connection
        connection.prepare("", sql, binds.map { _1[:type] })
        description = connection.describe_prepared("")
        types =
          Array.new(description.nparams) do |index|
            DB.query_single("SELECT format_type(?, NULL)", description.paramtype(index)).first
          end

        name = "data_explorer_reads_#{SecureRandom.hex(8)}"
        connection.async_exec(<<~SQL)
          CREATE FUNCTION pg_temp.#{name}(#{types.join(", ")}) RETURNS boolean LANGUAGE sql
          BEGIN ATOMIC
          SELECT EXISTS (
          #{sql}
          );
          END
        SQL
        oid, tree =
          DB.query_single(
            "SELECT unnest(ARRAY[oid::text, prosqlbody::text]) FROM pg_proc WHERE proname = ?",
            name,
          )
        reads = parse(oid.to_i, tree)
        raise ActiveRecord::Rollback
      end
      raise ValidationError.new("Could not tell what this query reads") if reads.nil?
      reads
    end

    def parse(oid, tree)
      relations = tree.scan(/:relid (\d+)/).flatten.map(&:to_i).uniq - [0]
      functions = tree.scan(/:(?:funcid|aggfnoid|winfnoid) (\d+)/).flatten.map(&:to_i).uniq
      operators = tree.scan(/:opno (\d+)/).flatten.map(&:to_i)
      operators |= tree.scan(/:opnos \(o ([\d ]+)\)/).flatten.flat_map { _1.split.map(&:to_i) }

      {
        whole_rows: tree.match?(/:varattno 0\b/),
        relations: DB.query(<<~SQL, relations: relations.presence || [0]),
          SELECT relname AS name, relnamespace = 'public'::regnamespace AS public
          FROM pg_class WHERE oid IN (:relations)
        SQL
        columns: DB.query(<<~SQL, oid:),
          SELECT c.relname AS table, a.attname AS name
          FROM pg_depend d
          JOIN pg_class c ON c.oid = d.refobjid
          JOIN pg_attribute a ON a.attrelid = d.refobjid AND a.attnum = d.refobjsubid
          WHERE d.classid = 'pg_proc'::regclass AND d.objid = :oid
            AND d.refclassid = 'pg_class'::regclass AND d.refobjsubid <> 0
        SQL
        functions:
          DB.query(
            <<~SQL,
            SELECT DISTINCT p.proname AS name, p.provolatile::text AS volatility,
              p.pronamespace = 'pg_catalog'::regnamespace AS builtin, e.extname AS extension
            FROM pg_proc p
            LEFT JOIN pg_depend d ON d.classid = 'pg_proc'::regclass AND d.objid = p.oid
              AND d.refclassid = 'pg_extension'::regclass AND d.deptype = 'e'
            LEFT JOIN pg_extension e ON e.oid = d.refobjid
            WHERE p.oid IN (:functions)
              OR p.oid IN (SELECT oprcode::oid FROM pg_operator WHERE oid IN (:operators))
          SQL
            functions: functions.presence || [0],
            operators: operators.presence || [0],
          ),
      }
    end
  end
end
