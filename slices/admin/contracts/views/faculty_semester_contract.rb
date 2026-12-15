# frozen_string_literal: true

module Admin
  module Contracts
    module Views
      class FacultySemesterContract < Dry::Validation::Contract
        params do
          optional(:faculty_id).filled(:integer)
          optional(:semester_id).filled(:integer)
        end
      end
    end
  end
end
