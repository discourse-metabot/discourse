# frozen_string_literal: true

module DiscourseDataExplorer
  module Policy
    # Whoever a report is shared with gets its results, so someone who can only
    # read some tables can't save or share one that reads others.
    class TablesAllowed < Service::PolicyBase
      delegate :query, to: :context, private: true

      attr_reader :reason

      def call
        DataExplorer.check_table_access!(query, guardian:)
        true
      rescue ValidationError => e
        @reason = e.message
        false
      end
    end
  end
end
