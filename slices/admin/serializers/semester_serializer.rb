# frozen_string_literal: true

module Admin
  module Serializers
    class SemesterSerializer < Admin::Serializer
      set_type :semester
      
      attributes :number, :start_year, :end_year
    end
  end
end