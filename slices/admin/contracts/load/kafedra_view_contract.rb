# frozen_string_literal: true

module Admin
  module Contracts
    module Load
      class KafedraViewContract < Dry::Validation::Contract
        params do
          required(:kafedra_id).filled(:integer)
          required(:semester_id).filled(:integer)
        end
      end
    end
  end
end
