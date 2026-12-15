# frozen_string_literal: true

module Admin
  module Serializers
    class AcademicTitleSerializer < Admin::Serializer
      set_type :academic_title
      
      attributes :name, :short_name
    end
  end
end