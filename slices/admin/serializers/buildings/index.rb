# frozen_string_literal: true

module Admin
  module Serializers
    module Buildings
      class Index
        def call(buildings)
          options = { include: [:building_type] }
          
          Admin::Serializers::BuildingSerializer.new(buildings, options).serializable_hash.to_json
        end
      end
    end
  end
end