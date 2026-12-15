# frozen_string_literal: true

module Admin
  module Contracts
    module Kafedras
      class CreateContract < Dry::Validation::Contract
        params do
          required(:kafedra).hash do
            required(:faculty_id).value(:integer)
            required(:name).filled(:string)
            required(:short_name).filled(:string)
          end
        end
      end
    end
  end
end
