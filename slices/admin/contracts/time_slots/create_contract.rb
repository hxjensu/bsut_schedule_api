# frozen_string_literal: true

module Admin
  module Contracts
    module TimeSlots
      class CreateContract < Dry::Validation::Contract
        params do
          required(:time_slot).hash do
            optional(:call_number).maybe(:integer)
            required(:start_time).filled(:string)
            required(:end_time).filled(:string)
          end
        end

        rule(:time_slot) do
          if value[:start_time] && value[:end_time] && value[:end_time] <= value[:start_time]
            key(%i[time_slot end_time]).failure("must be after start_time")
          end
        end
      end
    end
  end
end
