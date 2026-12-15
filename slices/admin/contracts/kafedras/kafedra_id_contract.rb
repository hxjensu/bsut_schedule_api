# frozen_string_literal: true

module Admin
  module Contracts
    module Kafedras
      class KafedraIdContract < Dry::Validation::Contract
        params do
          required(:kafedra_id).value(:integer)
        end
      end
    end
  end
end
