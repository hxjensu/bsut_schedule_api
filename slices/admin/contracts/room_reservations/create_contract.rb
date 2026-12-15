# frozen_string_literal: true

module Admin
  module Contracts
    module RoomReservations
      class CreateContract < Dry::Validation::Contract
        params do
          required(:room_reservation).hash do
            required(:room_id).value(:integer)
            required(:teacher_id).value(:integer)
            required(:reserved_date).value(:date)
            required(:time_slot_id).value(:integer)
            optional(:purpose).maybe(:string)
          end
        end
      end
    end
  end
end
