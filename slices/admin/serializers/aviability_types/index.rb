# frozen_string_literal: true

module Admin
  module Serializers
    module AviabilityTypes
      class Index
        def call(aviability_types)
          Admin::Serializers::AviabilityTypeSerializer.new(aviability_types).serializable_hash.to_json
        end
      end
    end
  end
end