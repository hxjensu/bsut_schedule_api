# frozen_string_literal: true

module Admin
  module Contracts
    module Semesters
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:semester).hash do
            optional(:number).value(:integer)
            optional(:start_year).value(:integer)
            optional(:end_year).value(:integer)
          end
        end
      end
    end
  end
end
