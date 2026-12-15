# frozen_string_literal: true

module Admin
  module Contracts
    module Load
      class FacultyViewContract < Dry::Validation::Contract
        params do
          required(:faculty_id).filled(:integer)
          required(:semester_id).filled(:integer)
        end
      end
    end
  end
end
