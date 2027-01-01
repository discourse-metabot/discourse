# frozen_string_literal: true

RSpec.describe DiscourseDataExplorer::TableAccess do
  fab!(:builder) { Fabricate(:user, refresh_auto_groups: true) }
  fab!(:role) { CollaboratorRole.create!(name: "Data team") }

  before do
    SiteSetting.data_explorer_enabled = true
    role.assignments.create!(user: builder)
    role.permissions.create!(permission: described_class::PERMISSION)
  end

  def run(sql, params = {})
    query = DiscourseDataExplorer::Query.new(name: "Q", sql:)
    result =
      DiscourseDataExplorer::DataExplorer.run_query(
        query,
        params,
        current_user: User.find(builder.id),
      )
    result[:error] ? result[:error].message : result[:pg_result].values
  end

  it "runs ordinary reports" do
    [
      "SELECT id, username, created_at FROM users ORDER BY id LIMIT 5",
      "SELECT u.username, count(*) FROM posts p JOIN users u ON u.id = p.user_id GROUP BY 1",
      "SELECT * FROM topics",
      "WITH t AS (SELECT * FROM topics) SELECT date_trunc('month', created_at)::date AS m, count(*) FROM t WHERE created_at > now() - interval '1 year' GROUP BY 1",
      "SELECT to_char(current_date, 'YYYY'), random() < 2, round(avg(views), 2) FROM topics",
      "SELECT string_agg(name, ', ' ORDER BY name), json_agg(id) FROM categories",
      "SELECT generate_series('2026-01-01'::date, '2026-01-03'::date, '1 day') AS day",
      "SELECT id, row_number() OVER (PARTITION BY user_id ORDER BY id) FROM posts WHERE raw ILIKE '%a%' OR similarity(raw, 'b') > 0.5",
      "SELECT a.id AS id, b.id AS id FROM topics a JOIN topics b USING (id)",
      "SELECT name FROM groups -- a comment",
    ].each { |sql| expect(run(sql)).to be_an(Array), "#{sql}: #{run(sql)}" }
  end

  it "keeps parameters working" do
    sql = <<~SQL
      -- [params]
      -- date :since = 2026-01-01
      -- int_list :ids = 1,2
      -- string :name = a
      -- null int :topic
      SELECT id FROM topics
      WHERE created_at > :since AND id IN (:ids) AND title <> :name
        AND (:topic IS NULL OR id = :topic)
    SQL
    expect(run(sql)).to eq([])
    expect(run(sql, "topic" => "5", "ids" => "3,4,5")).to eq([])
  end

  it "refuses tables that are off, however the SQL gets to them" do
    [
      "SELECT * FROM api_keys",
      "SELECT * FROM public.api_keys",
      'SELECT * FROM "api_keys"',
      'SELECT * FROM U&"\0061pi_keys"',
      "SELECT * FROM ONLY api_keys",
      "TABLE api_keys",
      "SELECT 1 WHERE EXISTS (SELECT 1 FROM api_keys)",
      "SELECT (SELECT max(key_hash) FROM api_keys)",
      "SELECT 1), leak AS (SELECT * FROM api_keys",
      "SELECT 1) SELECT * FROM api_keys --",
      "SELECT 1) SELECT * FROM api_keys /*",
      "SELECT 1 FROM topics WHERE id IN (SELECT id FROM api_keys)",
      "WITH topics AS (SELECT * FROM api_keys) SELECT * FROM topics",
      "SELECT t.id FROM topics t, LATERAL (SELECT * FROM api_keys LIMIT 1) k",
      "SELECT 1 UNION SELECT id FROM api_keys",
      "SELECT 1 ORDER BY (SELECT count(*) FROM api_keys)",
      "SELECT * FROM api_keys TABLESAMPLE SYSTEM (100)",
      "SELECT last_value FROM api_keys_id_seq",
      "SELECT (SELECT k FROM api_keys k LIMIT 1)::text",
      "SELECT ARRAY(SELECT key_hash FROM api_keys)",
      "SELECT 1 FROM topics WINDOW w AS (ORDER BY (SELECT 1 FROM api_keys))",
      "SELECT x.* FROM JSON_TABLE((SELECT json_agg(k) FROM api_keys k)::jsonb, '$[*]' COLUMNS (h text PATH '$.key_hash')) x",
      "SELECT 1 FROM topics GROUP BY GROUPING SETS ((id), ((SELECT 1 FROM api_keys)))",
      "SELECT 1 FROM topics WHERE id = ANY (SELECT id FROM api_keys)",
      "SELECT 1), gone AS (DELETE FROM api_keys RETURNING 1",
    ].each { |sql| expect(run(sql)).to match(/api_keys|syntax error/), sql }
  end

  it "refuses PostgreSQL's own tables, whose statistics hold values from any table" do
    [
      "SELECT most_common_vals FROM pg_stats WHERE tablename = 'site_settings'",
      "SELECT * FROM pg_catalog.pg_statistic",
      "SELECT query FROM pg_stat_activity",
      "SELECT * FROM information_schema.columns",
      "SELECT * FROM pg_settings",
    ].each { |sql| expect(run(sql)).to include("can't read these tables"), sql }
  end

  it "refuses functions that run SQL or read by name" do
    [
      "SELECT query_to_xml('SELECT * FROM api_keys', true, true, '')",
      "SELECT table_to_xml('api_keys', true, true, '')",
      "SELECT schema_to_xml('public', true, true, '')",
      "SELECT database_to_xml(true, true, '')",
      "SELECT * FROM ts_stat('SELECT to_tsvector(key_hash) FROM api_keys')",
      "SELECT ts_rewrite('a'::tsquery, 'SELECT to_tsquery(key_hash), to_tsquery(key_hash) FROM api_keys')",
      "SELECT pg_read_file('/etc/passwd')",
      "SELECT pg_ls_dir('.')",
      "SELECT set_config('search_path', 'pg_catalog', false)",
      "SELECT current_setting('data_directory')",
      "SELECT pg_sleep(1)",
      "SELECT nextval('api_keys_id_seq')",
      "SELECT lo_get(1)",
      "SELECT * FROM pg_stat_get_activity(NULL)",
      "SELECT count(*) FROM topics GROUP BY query_to_xml('SELECT 1', true, true, '')::text",
      "SELECT 1 FROM topics LIMIT (SELECT length(query_to_xml('SELECT 1', true, true, '')::text))",
    ].each { |sql| expect(run(sql)).to include("can't use these functions"), "#{sql}: #{run(sql)}" }
  end

  it "refuses views and functions, which can read other tables" do
    DB.exec("CREATE VIEW key_view AS SELECT key_hash FROM api_keys")
    expect(run("SELECT * FROM key_view")).to include("key_view")
    DB.exec(<<~SQL)
      CREATE FUNCTION leak() RETURNS SETOF text LANGUAGE sql STABLE
      AS 'SELECT key_hash::text FROM api_keys'
    SQL
    expect(run("SELECT leak()")).to include("leak")
  end

  it "hides sensitive columns of the tables that are on" do
    expect(run("SELECT ip_address FROM users")).to include("users.ip_address")
    expect(run("SELECT * FROM users")).to include("users.ip_address")
    expect(run("SELECT id FROM users WHERE host(ip_address) LIKE '1%'")).to include(
      "users.ip_address",
    )
    expect(run("SELECT id FROM users u ORDER BY u.ip_address")).to include("users.ip_address")
    expect(run("SELECT a.id FROM users a JOIN users b USING (ip_address)")).to include(
      "users.ip_address",
    )
    expect(run("SELECT x FROM users AS y(x1, x2, x)")).to be_an(Array)
    expect(run("SELECT email_password FROM groups")).to include("groups.email_password")
    [
      "SELECT row_to_json(u) FROM users u",
      "SELECT u::text FROM users u",
      "SELECT to_jsonb(u.*) FROM users u",
      "SELECT x FROM (SELECT u AS x FROM users u) s",
      "SELECT count(u) FROM users u",
    ].each { |sql| expect(run(sql)).to match(/users/), sql }
    expect(run("SELECT count(*) FROM users")).to be_an(Array)
  end

  it "adds up a person's roles" do
    other = CollaboratorRole.create!(name: "Email team")
    other.assignments.create!(user: builder)
    other.permissions.create!(
      permission: described_class::PERMISSION,
      scope: "some",
      target_names: ["user_emails"],
    )
    expect(run("SELECT email FROM user_emails")).to be_an(Array)
    expect(run("SELECT id FROM topics")).to eq([])
    expect(run("SELECT id FROM api_keys")).to include("api_keys")
    other.permissions.update_all(scope: "all")
    expect(run("SELECT id FROM api_keys")).to eq([])
  end

  it "leaves nothing behind" do
    expect { run("SELECT id FROM topics") }.not_to change {
      DB.query_single("SELECT count(*) FROM pg_proc")
    }
  end

  it "opens a privileged column only when a role names it" do
    role.permissions.update_all(target_names: ["users.ip_address"])
    expect(run("SELECT ip_address FROM users")).to be_an(Array)
    expect(run("SELECT registration_ip_address FROM users")).to include(
      "users.registration_ip_address",
    )
    role.permissions.update_all(scope: "some", target_names: ["users"])
    expect(run("SELECT ip_address FROM users")).to include("users.ip_address")
    expect(run("SELECT id FROM topics")).to include("topics")
  end

  it "keeps out tables and columns a role denies, unless another role opens them" do
    role.permissions.update_all(denied_names: %w[posts topics.title])
    expect(run("SELECT id FROM posts")).to include("posts")
    expect(run("SELECT title FROM topics")).to include("topics.title")
    expect(run("SELECT to_json(t) FROM topics t")).to include("topics")
    expect(run("SELECT id FROM topics")).to eq([])

    other = CollaboratorRole.create!(name: "Content team")
    other.assignments.create!(user: builder)
    other.permissions.create!(
      permission: described_class::PERMISSION,
      scope: "some",
      target_names: %w[posts topics],
    )
    expect(run("SELECT p.id, t.title FROM posts p JOIN topics t ON t.id = p.topic_id")).to eq([])
  end

  it "keeps out the tables and columns a plugin registers" do
    plugin = Plugin::Instance.new(nil, "/tmp/privileged_plugin.rb")
    expect(run("SELECT id FROM badges")).to be_an(Array)
    plugin.register_privileged_table("badges")
    plugin.register_privileged_table("tags", columns: %w[description])
    expect(run("SELECT id FROM badges")).to include("badges")
    expect(run("SELECT description FROM tags")).to include("tags.description")
    expect(run("SELECT name FROM tags")).to eq([])

    role.permissions.update_all(target_names: %w[badges tags.description])
    expect(run("SELECT id FROM badges")).to be_an(Array)
    expect(run("SELECT description FROM tags")).to eq([])
  ensure
    DiscoursePluginRegistry.privileged_tables.reject! { %w[badges tags].include?(_1.first) }
  end

  it "offers privileged names to allow, and the rest to deny" do
    ids = ->(**options) { described_class.search("", **options).pluck(:id) }
    expect(ids.(scope: "standard")).to include("api_keys", "users.ip_address").and(
      exclude("topics"),
    )
    expect(ids.(scope: "standard", deny: true)).to include("topics").and(exclude("api_keys"))
    expect(ids.(scope: "some")).to include("topics", "api_keys", "users.ip_address")
    expect(described_class.search("users.", scope: "standard", deny: true).pluck(:id)).to include(
      "users.username",
    ).and(exclude("users.ip_address"))
  end

  # Nothing is off because of its name: whoever adds a table like this registers
  # it, in PrivilegedData or with `register_privileged_table`.
  it "has every bundled table and column that looks like a secret registered" do
    secret = /(secret|password|private_key|api_key|access_token|token_hash|key_hash|share_key)\z/
    missing =
      described_class.tables.flat_map do |table|
        next [] if PrivilegedData.table?(table)
        columns =
          DiscourseDataExplorer::DataExplorer.schema[table].pluck("column_name").grep(secret)
        (columns - PrivilegedData.columns(table)).map { "#{table}.#{_1}" }
      end
    expect(missing).to be_empty
  end

  it "registers only tables and columns that exist" do
    tables = PrivilegedData.tables | PrivilegedData.tables_with_columns
    expect(tables - described_class.tables).to be_empty
    PrivilegedData.tables_with_columns.each do |table|
      columns = DiscourseDataExplorer::DataExplorer.schema[table].pluck("column_name")
      expect(PrivilegedData.columns(table) - columns).to be_empty, table
    end
  end
end
