# frozen_string_literal: true

module Admin
  module Serializers
    module BuildingTypes
      class Index
        def call(buildings)
          Admin::Serializers::BuildingTypeSerializer.new(buildings).serializable_hash.to_json
        end
      end
    end
  end
end