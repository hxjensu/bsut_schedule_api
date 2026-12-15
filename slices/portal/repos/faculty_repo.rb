# frozen_string_literal: true

module Portal
  module Repos
    class FacultyRepo < Portal::DB::Repo
      def all_recent(page:, per_page:)
        scheduled.page(page).per_page(per_page).to_a
      end

      private

      def scheduled
        faculties.where(id: schedule_presence.faculty_ids)
      end
    end
  end
end
