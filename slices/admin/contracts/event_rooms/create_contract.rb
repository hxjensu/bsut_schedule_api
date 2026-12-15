# frozen_string_literal: true

module Admin
  module Contracts
    module EventRooms
      class CreateContract < Dry::Validation::Contract
        params do
          required(:event_room).hash do
            required(:event_id).value(:integer)
            required(:room_id).value(:integer)
          end
        end
      end
    end
  end
end
