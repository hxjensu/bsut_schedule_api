# frozen_string_literal: true

module Admin
  module Contracts
    module RoomTypes
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:room_type).hash do
            optional(:activity_type_id).value(:integer)
            optional(:name).filled(:string, max_size?: 25)
          end
        end
      end
    end
  end
end
