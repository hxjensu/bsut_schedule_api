# frozen_string_literal: true

module Admin
  module Structs
    class StudentGroupSemester < Admin::DB::Struct
      # course_number is derived from the loaded semester and student_group associations.
      # Guards are required: list endpoints may load this struct without the full graph.
      def course_number
        return nil unless attributes.key?(:semester) && attributes.key?(:student_group)
        return nil unless semester && student_group

        admission_year = year_for(student_group.year_of_admission)
        semester.start_year - admission_year + 1
      end

      private

      def year_for(value)
        case value
        when Date   then value.year
        when String then Date.parse(value).year
        else        value.to_i
        end
      end
    end
  end
end
