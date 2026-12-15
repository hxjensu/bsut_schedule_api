# frozen_string_literal: true

module Admin
  module Serializers
    class FacultySerializer < Admin::Serializer
      set_type :faculty
      
      attributes :name, :short_name
    end
  end
end