# frozen_string_literal: true

module Map
  module Contracts
    module Routes
      class RoomToRoomContract < Dry::Validation::Contract
        params do
          required(:from).filled(:integer)
          required(:to).filled(:integer)
        end
      end
    end
  end
end
