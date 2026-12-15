# frozen_string_literal: true

module Admin
  module Contracts
    module Specialities
      class CreateContract < Dry::Validation::Contract
        params do
          required(:speciality).hash do
            required(:faculty_id).value(:integer)
            required(:name).filled(:string)
            required(:duration_of_study).value(:integer)
          end
        end
      end
    end
  end
end
