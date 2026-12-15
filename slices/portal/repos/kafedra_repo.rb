# frozen_string_literal: true

module Portal
  module Repos
    class KafedraRepo < Portal::DB::Repo
      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def search(query)
        scheduled.search(query).combine(:faculty).to_a
      end

      def find(id)
        aggregate.by_pk(id.to_i).one
      end

      private

      def scheduled
        kafedras.where(id: schedule_presence.kafedra_ids)
      end

      def aggregate
        scheduled.combine(:faculty)
      end
    end
  end
end
