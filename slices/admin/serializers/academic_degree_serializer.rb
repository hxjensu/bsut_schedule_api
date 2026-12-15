# frozen_string_literal: true

module Admin
  module Serializers
    class AcademicDegreeSerializer < Admin::Serializer
      set_type :academic_degree
      
      attributes :name, :short_name
    end
  end
end