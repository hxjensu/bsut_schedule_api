# frozen_string_literal: true

module Admin
  module Contracts
    module Specialities
      class StudentGroupsContract < Dry::Validation::Contract
        params do
          required(:speciality_id).value(:integer)
        end
      end
    end
  end
end
