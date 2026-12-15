# frozen_string_literal: true

module Admin
  module Contracts
    module WeekdayTransfers
      class CreateContract < Dry::Validation::Contract
        params do
          required(:weekday_transfer).hash do
            required(:transfer_date).value(:date)
            required(:follows_weekday).value(:integer, gteq?: 1, lteq?: 6)
            optional(:student_group_id).maybe(:integer)
            optional(:reason).maybe(:string)
          end
        end
      end
    end
  end
end
