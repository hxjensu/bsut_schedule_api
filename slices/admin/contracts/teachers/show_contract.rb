# frozen_string_literal: true

module Admin
  module Contracts
    module Teachers
      class ShowContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer, gt?: 0)
        end
      end
    end
  end
end
