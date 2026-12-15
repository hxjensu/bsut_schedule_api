# frozen_string_literal: true

module Portal
  module Repos
    class RoomRepo < Portal::DB::Repo
      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def find(id)
        aggregate.by_pk(id.to_i).one
      end

      # Case-insensitive match on the two columns a person actually types: the
      # room number and its name. Paginates in SQL, deliberately unlike
      # TeacherRepo#search_by_fio, which ignores page/per_page and returns every
      # match in one response -- that forces callers to slice client-side and
      # breaks Prev/Next for large result sets.
      def search(query, page:, per_page:)
        rooms
          .where(id: schedule_presence.room_ids)
          .where(search_condition(query))
          .combine(:building, :room_type)
          .page(page)
          .per_page(per_page)
          .to_a
      end

      private

      def aggregate
        rooms.where(id: schedule_presence.room_ids).combine(:building, :room_type)
      end

      # `%`, `_` and `\` are LIKE metacharacters; escaping them keeps a search
      # for "10%" a literal search rather than a wildcard that matches the table.
      def search_condition(query)
        pattern = "%#{query.to_s.strip.gsub(/[\\%_]/) { |ch| "\\#{ch}" }}%"

        Sequel.|(Sequel.ilike(:number, pattern), Sequel.ilike(:name, pattern))
      end
    end
  end
end
