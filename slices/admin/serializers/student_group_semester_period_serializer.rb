# frozen_string_literal: true

module Admin
  module Serializers
    class StudentGroupSemesterPeriodSerializer < Admin::Serializer
      set_type :student_group_semester_period

      attributes :student_group_semester_id, :period_kind, :start_date, :end_date, :created_at
    end
  end
end
