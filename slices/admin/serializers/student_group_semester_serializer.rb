# frozen_string_literal: true

module Admin
  module Serializers
    class StudentGroupSemesterSerializer < Admin::Serializer
      set_type :student_group_semester

      attributes :students_now, :duration, :course_number

      belongs_to :semester,
                 serializer: Admin::Serializers::SemesterSerializer,
                 id_method_name: :semester_id

      belongs_to :student_group,
                 serializer: Admin::Serializers::StudentGroupSerializer,
                 id_method_name: :group_id
    end
  end
end
