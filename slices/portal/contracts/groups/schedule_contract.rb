# frozen_string_literal: true

module Portal
  module Contracts
    module Groups
      class ScheduleContract < Dry::Validation::Contract
        params do
          required(:group_semester_id).value(:integer, gt?: 0)
          optional(:date).value(:string, format?: /\A\d{4}-\d{2}-\d{2}\z/)
        end
      end
    end
  end
end
