# frozen_string_literal: true

module Portal
  module Contracts
    module Kafedras
      class TeachersContract < Dry::Validation::Contract
        params do
          required(:kafedra_id).value(:integer, gt?: 0)
        end
      end
    end
  end
end
