# frozen_string_literal: true

module Admin
  module Contracts
    module Semesters
      class CreateContract < Dry::Validation::Contract
        params do
          required(:semester).hash do
            required(:number).value(:integer)
            required(:start_year).value(:integer)
            required(:end_year).value(:integer)
          end
        end
      end
    end
  end
end
