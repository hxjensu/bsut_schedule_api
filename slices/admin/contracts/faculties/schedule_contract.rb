# frozen_string_literal: true

module Admin
  module Contracts
    module Faculties
      class ScheduleContract < Dry::Validation::Contract
        params do
          required(:faculty_id).value(:integer)
          required(:semester_id).value(:integer)
        end
      end
    end
  end
end
