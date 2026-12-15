# frozen_string_literal: true

module Admin
  module Contracts
    module Load
      class StreamContract < Dry::Validation::Contract
        params do
          required(:semester_id).filled(:integer)
          required(:faculty_id).filled(:integer)
        end
      end
    end
  end
end
