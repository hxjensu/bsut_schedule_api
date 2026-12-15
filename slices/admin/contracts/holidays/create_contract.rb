# frozen_string_literal: true

module Admin
  module Contracts
    module Holidays
      class CreateContract < Dry::Validation::Contract
        params do
          required(:holiday).hash do
            required(:holiday_date).value(:date)
            required(:name).filled(:string)
            optional(:makeup_date).maybe(:date)
          end
        end

        rule(:holiday) do
          holiday = value
          if holiday[:makeup_date] && holiday[:makeup_date] == holiday[:holiday_date]
            key(%i[holiday makeup_date]).failure("must differ from the nonworking date")
          end
        end
      end
    end
  end
end
