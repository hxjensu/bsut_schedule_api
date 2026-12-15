# frozen_string_literal: true

module Admin
  module Serializers
    class BuildingTypeSerializer < Admin::Serializer
      set_type :building_type
      
      attributes :name, :short_name
    end
  end
end