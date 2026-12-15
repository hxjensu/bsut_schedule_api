# frozen_string_literal: true

module Admin
  module Contracts
    module Kafedras
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:kafedra).hash do
            optional(:faculty_id).value(:integer)
            optional(:name).filled(:string)
            optional(:short_name).filled(:string)
          end
        end
      end
    end
  end
end
