# frozen_string_literal: true

module Admin
  module Contracts
    module TimeSlots
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:time_slot).hash do
            optional(:call_number).maybe(:integer)
            optional(:start_time).maybe(:string)
            optional(:end_time).maybe(:string)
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
