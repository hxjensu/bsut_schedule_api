# frozen_string_literal: true

module Admin
  module Serializers
    # GET /admin/views/teacher_constraints — flat read model backed by
    # mv_teacher_time_constraints.
    class TeacherConstraintsViewSerializer < Admin::Serializer
      set_type :teacher_constraint
      set_id :constraint_id

      attributes :teacher_id, :teacher_fio, :semester_id, :start_year, :end_year,
                 :semester_number, :time_slot_id, :time_slot_start_time, :time_slot_end_time,
                 :week_type_id, :week_type_name, :day_of_week, :is_available
    end
  end
end
