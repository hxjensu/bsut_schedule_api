# frozen_string_literal: true

module Admin
  module Contracts
    module Rooms
      class OccupancyContract < Dry::Validation::Contract
        DATE_FORMAT = /\A\d{4}-\d{2}-\d{2}\z/

        params do
          required(:room_id).value(:integer)
          optional(:date).maybe(:string)
        end

        rule(:date) do
          next unless key? && value

          key.failure("is not a valid date") unless DATE_FORMAT.match?(value)
        end
      end
    end
  end
end
