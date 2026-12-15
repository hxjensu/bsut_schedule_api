# frozen_string_literal: true

module Admin
  module Contracts
    module RoomReservations
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:room_reservation).hash do
            optional(:room_id).value(:integer)
            optional(:teacher_id).value(:integer)
            optional(:reserved_date).value(:date)
            optional(:time_slot_id).value(:integer)
            optional(:purpose).maybe(:string)
          end
        end
      end
    end
  end
end
