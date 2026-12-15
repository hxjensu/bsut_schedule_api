# frozen_string_literal: true

module Admin
  module Contracts
    module Rooms
      class CreateContract < Dry::Validation::Contract
        params do
          required(:room).hash do
            required(:building_id).value(:integer)
            required(:room_type_id).value(:integer)
            optional(:name).maybe(:string, max_size?: 30)
            optional(:number).maybe(:string, max_size?: 20)
            optional(:capacity).maybe(:integer, gt?: 0)
          end
        end
      end
    end
  end
end
