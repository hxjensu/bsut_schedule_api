# frozen_string_literal: true

module Admin
  module Relations
    class StudentGroupSemesterPeriods < Admin::DB::Relation
      schema :student_group_semester_periods, infer: true
    end
  end
end
