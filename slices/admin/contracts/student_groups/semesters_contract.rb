# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroups
      class SemestersContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
        end
      end
    end
  end
end
