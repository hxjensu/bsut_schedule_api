# frozen_string_literal: true

module Admin
  module Contracts
    module Me
      module ScheduleWishes
        class IndexContract < Dry::Validation::Contract
          params do
            required(:semester_id).filled(:integer, gt?: 0)
          end
        end
      end
    end
  end
end
