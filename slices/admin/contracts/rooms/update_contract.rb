# frozen_string_literal: true

module Admin
  module Contracts
    module Rooms
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:room).hash do
            optional(:building_id).value(:integer)
            optional(:room_type_id).value(:integer)
            optional(:name).maybe(:string, max_size?: 30)
            optional(:number).maybe(:string, max_size?: 20)
            optional(:capacity).maybe(:integer, gt?: 0)
          end
        end
      end
    end
  end
end
