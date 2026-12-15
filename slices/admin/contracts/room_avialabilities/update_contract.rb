# frozen_string_literal: true

module Admin
  module Contracts
    module RoomAvialabilities
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:room_avialability).hash do
            optional(:room_id).value(:integer)
            optional(:aviability_type_id).value(:integer)
            optional(:name).filled(:string)
            optional(:number).maybe(:integer)
          end
        end
      end
    end
  end
end
