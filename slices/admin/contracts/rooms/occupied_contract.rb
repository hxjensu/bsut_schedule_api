# frozen_string_literal: true

module Admin
  module Contracts
    module Rooms
      class OccupiedContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          optional(:call_number).maybe(:integer)
          optional(:time).maybe(:time)
        end

        rule(:call_number, :time) do
          if values[:call_number] && values[:time]
            key.failure('нельзя передавать call_number и time одновременно')
          end
        end
      end
    end
  end
end
