# frozen_string_literal: true

module DiscourseDataExplorer
  # The queries a role can be limited to (CollaboratorPermissions).
  module DelegableQueries
    def self.search(term)
      saved = Query.visible.order(:name)
      saved = saved.where("name ILIKE ?", "%#{Query.sanitize_sql_like(term)}%") if term.present?
      as_targets(saved.limit(30).to_a + Query.unpersisted_defaults(search: term.presence))
    end

    def self.named(ids)
      as_targets(Query.visible.where(id: ids).to_a + Query.unpersisted_defaults).select do
        ids.include?(_1[:id])
      end
    end

    # What the groups someone is in let them run.
    def self.shared_with(user)
      QueryGroup
        .joins(:query)
        .where(group_id: user.group_ids, data_explorer_queries: { hidden: false })
        .includes(:query, :group)
        .group_by(&:group)
        .map { |group, rows| { group:, targets: as_targets(rows.map(&:query)) } }
    end

    def self.as_targets(queries)
      queries.map { { id: _1.id, name: _1.name } }
    end
    private_class_method :as_targets
  end
end
