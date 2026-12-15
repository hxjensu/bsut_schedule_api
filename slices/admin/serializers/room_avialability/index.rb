# frozen_string_literal: true

module Admin
  module Serializers
    module RoomAvialability
      class Index
        def call(aviability_types)
          options = { include: [:room, :aviability_type] }
          
          Admin::Serializers::RoomAvialabilitySerializer.new(aviability_types, options).serializable_hash.to_json
        end
      end
    end
  end
end