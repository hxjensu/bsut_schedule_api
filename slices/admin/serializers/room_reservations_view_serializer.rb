# frozen_string_literal: true

module Admin
  module Serializers
    # GET /admin/views/room_reservations — flat read model backed by
    # mv_room_reservations.
    class RoomReservationsViewSerializer < Admin::Serializer
      set_type :room_reservation_view
      set_id :reference_id

      attributes :room_id, :room_name, :room_number, :priority_level, :teaching_assignment_id,
                 :teacher_on_kafedra_id, :teacher_id, :teacher_fio, :kafedra_id, :faculty_id,
                 :kafedra_name, :requirement_id, :activity_type_id, :activity_type_name,
                 :subject_id, :subject_name, :subject_short_name, :semester_id, :start_year,
                 :end_year, :semester_number
    end
  end
end
