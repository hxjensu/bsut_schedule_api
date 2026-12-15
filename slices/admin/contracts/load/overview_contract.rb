# frozen_string_literal: true

module Admin
  module Contracts
    module Load
      class OverviewContract < Dry::Validation::Contract
        params do
          required(:semester_id).filled(:integer)
          optional(:faculty_id).maybe(:integer)
        end
      end
    end
  end
end
