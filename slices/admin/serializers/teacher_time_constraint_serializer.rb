# frozen_string_literal: true

module Admin
  module Serializers
    class TeacherTimeConstraintSerializer < Admin::Serializer
      set_type :teacher_time_constraint

      attributes :teacher_id, :time_slot_id, :week_type_id,
                 :day_of_week, :is_available, :semester_id
    end
  end
end
