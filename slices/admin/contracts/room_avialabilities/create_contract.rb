# frozen_string_literal: true

module Admin
  module Contracts
    module RoomAvialabilities
      class CreateContract < Dry::Validation::Contract
        params do
          required(:room_avialability).hash do
            required(:room_id).value(:integer)
            required(:aviability_type_id).value(:integer)
            required(:name).filled(:string)
            optional(:number).maybe(:integer)
          end
        end
      end
    end
  end
end
