# frozen_string_literal: true

module Admin
  module Contracts
    module Faculties
      class KafedrasContract < Dry::Validation::Contract
        params do
          required(:faculty_id).filled(:integer)
        end
      end
    end
  end
end
