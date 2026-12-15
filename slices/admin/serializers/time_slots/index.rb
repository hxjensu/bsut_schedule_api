# frozen_string_literal: true

module Admin
  module Serializers
    module TimeSlots
      class Index
        def call(resource)
          Admin::Serializers::TimeSlotSerializer.new(resource).serializable_hash.to_json
        end
      end
    end
  end
end
