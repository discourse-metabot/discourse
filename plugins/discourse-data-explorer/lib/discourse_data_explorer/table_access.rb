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
    MAX_NAMES = 500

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

      # Whether a role with these tables has to be trusted like an admin.
      def full_trust?(scope, names)
        scope == "all" || Array(names).any? { PrivilegedData.include?(_1) }
      end

      # What a role can name (CollaboratorPermissions): tables, and columns as
      # "table.column". Privileged ones are for allowing; `deny` is for the rest.
      def search(term, scope: nil, deny: false)
        term = term.downcase
        names =
          if deny
            open_names(columns: term.include?("."))
          elsif scope == STANDARD
            privileged_names
          else
            tables | privileged_names
          end
        names = names.select { _1.include?(term) } if term.present?
        named(names.sort.first(MAX_NAMES))
      end

      def named(names)
        names.map { { id: _1, name: _1, sensitive: PrivilegedData.include?(_1) } }
      end

      def tables = DataExplorer.schema.compact.keys

      private

      def privileged_names
        tables.flat_map do |table|
          next [table] if PrivilegedData.table?(table)
          PrivilegedData.columns(table).map { "#{table}.#{_1}" }
        end
      end

      # Any column can be denied, which is too many to list unasked.
      def open_names(columns:)
        open = tables.reject { PrivilegedData.table?(_1) }
        return open if !columns
        open.flat_map do |table|
          names = DataExplorer.schema[table].pluck("column_name") - PrivilegedData.columns(table)
          names.map { "#{table}.#{_1}" }
        end
      end
    end

    # What one role opens: every table that isn't privileged or denied, or only
    # those it names.
    class Limit
      def initialize(scope:, targets:, denied: [])
        @scope = scope
        @allowed = targets.to_set
        @denied = denied.to_set
      end

      def table?(table)
        return true if @allowed.include?(table)
        return false if @scope != STANDARD
        !PrivilegedData.table?(table) && !@denied.include?(table)
      end

      # Naming a privileged table is choosing to show what's in it.
      def hidden_columns(table)
        denied = @denied.filter_map { _1.delete_prefix("#{table}.") if _1.start_with?("#{table}.") }
        PrivilegedData.columns(table).reject { @allowed.include?("#{table}.#{_1}") } | denied
      end
    end
    private_constant :Limit

    # `limits` are the user's roles, which add up: what one denies, another can
    # still open.
    def initialize(limits)
      @limits = limits.map { Limit.new(**_1) }
    end

    # Anything else there is to read from, such as a view, isn't a table to open.
    def table?(name)
      DataExplorer.schema[name].present? && @limits.any? { _1.table?(name) }
    end

    def hidden_columns(table)
      @limits.select { _1.table?(table) }.map { _1.hidden_columns(table) }.reduce(:&) || []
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
