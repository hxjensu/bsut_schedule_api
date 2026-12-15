# frozen_string_literal: true

module Admin
  module Contracts
    module Semesters
      class CreateContract < Dry::Validation::Contract
        params do
          required(:semester).hash do
            required(:start_year).value(:integer)
            required(:end_year).value(:integer)
            required(:number).value(:integer, included_in?: [1, 2])
          end
        end
      end
    end
  end
end
