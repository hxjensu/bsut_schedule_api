# frozen_string_literal: true

module Admin
  module Contracts
    module Me
      # teacher_id and created_by_id deliberately are not accepted: both are
      # derived from the authenticated account in the action.
      class RoomReservationsCreateContract < Dry::Validation::Contract
        params do
          required(:room_reservation).hash do
            required(:room_id).value(:integer)
            required(:reserved_date).value(:date)
            required(:time_slot_id).value(:integer)
            optional(:purpose).maybe(:string)
          end
        end
      end
    end
  end
end
