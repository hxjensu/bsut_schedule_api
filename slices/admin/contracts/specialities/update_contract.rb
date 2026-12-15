# frozen_string_literal: true

module Admin
  module Contracts
    module Specialities
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:speciality).hash do
            optional(:faculty_id).value(:integer)
            optional(:name).filled(:string)
            optional(:duration_of_study).value(:integer)
          end
        end
      end
    end
  end
end
