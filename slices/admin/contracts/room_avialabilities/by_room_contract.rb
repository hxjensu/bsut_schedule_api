# frozen_string_literal: true

module Admin
  module Contracts
    module RoomAvialabilities
      class ByRoomContract < Dry::Validation::Contract
        params do
          required(:room_id).filled(:integer)
        end
      end
    end
  end
end
