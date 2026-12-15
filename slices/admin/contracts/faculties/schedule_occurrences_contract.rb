# frozen_string_literal: true

module Admin
  module Contracts
    module Faculties
      class ScheduleOccurrencesContract < Dry::Validation::Contract
        DATE_FORMAT = /\A\d{4}-\d{2}-\d{2}\z/

        params do
          required(:faculty_id).value(:integer, gt?: 0)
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
