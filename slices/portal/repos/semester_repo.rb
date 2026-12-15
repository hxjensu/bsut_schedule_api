# frozen_string_literal: true

module Portal
  module Repos
    class SemesterRepo < Portal::DB::Repo
      def all_recent(page:, per_page:)
        scheduled.page(page).per_page(per_page).to_a
      end

      def all
        scheduled.to_a
      end

      private

      def scheduled
        semesters.where(id: schedule_presence.semester_ids)
      end
    end
  end
end
