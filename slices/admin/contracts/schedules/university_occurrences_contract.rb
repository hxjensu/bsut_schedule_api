# frozen_string_literal: true

module Admin
  module Contracts
    module Schedules
      class UniversityOccurrencesContract < Dry::Validation::Contract
        DATE_FORMAT = /\A\d{4}-\d{2}-\d{2}\z/

        params do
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
