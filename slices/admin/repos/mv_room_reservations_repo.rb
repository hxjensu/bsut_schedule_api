# frozen_string_literal: true

module Admin
  module Repos
    class MvRoomReservationsRepo < Admin::DB::Repo
      def for_faculty_and_semester(faculty_id:, semester_id:)
        mv_room_reservations.for_faculty_and_semester(faculty_id:, semester_id:).to_a
      end

      def for_faculty(faculty_id)
        mv_room_reservations.for_faculty(faculty_id).to_a
      end

      def for_semester(semester_id)
        mv_room_reservations.for_semester(semester_id).to_a
      end
    end
  end
end
