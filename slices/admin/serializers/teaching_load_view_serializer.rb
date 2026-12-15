# frozen_string_literal: true

module Admin
  module Serializers
    # GET /admin/views/teaching_load — flat read model backed by mv_teaching_load.
    class TeachingLoadViewSerializer < Admin::Serializer
      set_type :teaching_load
      set_id :requirement_id

      attributes :stream_id, :group_semester_id, :subject_id, :kafedra_id, :course, :group_id,
                 :group_year_of_admission, :students_now, :semester_id, :start_year, :end_year,
                 :semester_number, :speciality_id, :speciality_name, :faculty_id, :faculty_name,
                 :subject_name, :subject_short_name, :kafedra_name, :requirement_id,
                 :activity_type_id, :activity_type_name, :hours_assigned, :hours_per_event,
                 :requires_consecutive_pairs, :split_strategy
    end
  end
end
