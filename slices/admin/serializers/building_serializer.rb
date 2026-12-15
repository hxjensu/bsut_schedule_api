# frozen_string_literal: true

module Admin
  module Serializers
    class BuildingSerializer < Admin::Serializer
      set_type :building
      
      attributes :number

      belongs_to :building_type, serializer: Admin::Serializers::BuildingTypeSerializer
    end
  end
end