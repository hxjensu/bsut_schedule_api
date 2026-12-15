# frozen_string_literal: true

module Admin
  module Serializers
    module Me
      class RoomReservations
        def call(reservations)
          Admin::Serializers::RoomReservationSerializer.new(reservations).serializable_hash.to_json
        end
      end
    end
  end
end
