# frozen_string_literal: true

module Admin
  module Contracts
    module Schedules
      class UniversityGridContract < Dry::Validation::Contract
        params do
          required(:semester_id).value(:integer)
        end
      end
    end
  end
end
