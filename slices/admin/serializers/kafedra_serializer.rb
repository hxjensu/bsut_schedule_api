# frozen_string_literal: true

module Admin
  module Serializers
    class KafedraSerializer < Admin::Serializer
      set_type :kafedra
      
      attributes :name, :short_name

      belongs_to :faculty, serializer: Admin::Serializers::FacultySerializer
    end
  end
end