# frozen_string_literal: true

module Admin
  module Contracts
    module RoomTypes
      class CreateContract < Dry::Validation::Contract
        params do
          required(:room_type).hash do
            required(:activity_type_id).value(:integer)
            required(:name).filled(:string, max_size?: 25)
          end
        end
      end
    end
  end
end
