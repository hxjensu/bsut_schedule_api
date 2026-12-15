# frozen_string_literal: true

module Admin
  module Serializers
    class StudyingGroupSerializer < Admin::Serializer
      set_type :studying_group

      attribute(:funding_basis) { |r| r.funding_basis }
  attribute(:year_of_admission)   { |r| r.year_of_admission }
      attribute(:speciality_id)       { |r| r.speciality_id }
      attribute(:speciality_name)     { |r| r.speciality_name }
      attribute(:faculty_id)          { |r| r.faculty_id }
      attribute(:duration_of_study)   { |r| r.duration_of_study }
      attribute(:students_now)        { |r| r.students_now }
      attribute(:group_semester_id)   { |r| r.group_semester_id }
      attribute(:course)              { |r| r.course }
      attribute(:is_studying)         { |_r| true }
    end
  end
end
