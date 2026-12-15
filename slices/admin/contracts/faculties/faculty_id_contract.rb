# frozen_string_literal: true

module Admin
  module Contracts
    module Faculties
      class FacultyIdContract < Dry::Validation::Contract
        params do
          required(:faculty_id).value(:integer)
        end
      end
    end
  end
end
