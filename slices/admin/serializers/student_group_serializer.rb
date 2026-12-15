# frozen_string_literal: true

module Admin
  module Serializers
    class StudentGroupSerializer < Admin::Serializer
      set_type :student_group
      
      attributes :year_of_admission, :funding_basis

      belongs_to :speciality, serializer: Admin::Serializers::SpecialitySerializer
    end
  end
end