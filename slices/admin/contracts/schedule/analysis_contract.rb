# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      class AnalysisContract < Dry::Validation::Contract
        params do
          required(:semester_id).filled(:integer, gt?: 0)
          optional(:faculty_id).filled(:integer, gt?: 0)
        end
      end
    end
  end
end
