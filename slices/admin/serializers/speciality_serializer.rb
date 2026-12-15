# frozen_string_literal: true

module Admin
  module Serializers
    class SpecialitySerializer < Admin::Serializer
      set_type :speciality

      attributes :name, :duration_of_study

      belongs_to :faculty, serializer: Admin::Serializers::FacultySerializer
    end
  end
end