# frozen_string_literal: true

module Admin
  module Contracts
    module Load
      class GroupViewContract < Dry::Validation::Contract
        params do
          required(:id).filled(:integer)
        end
      end
    end
  end
end
