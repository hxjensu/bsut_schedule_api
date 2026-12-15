# frozen_string_literal: true

module Admin
  module Contracts
    module Subjects
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:subject).hash do
            optional(:name).filled(:string, max_size?: 50)
            optional(:short_name).filled(:string, max_size?: 50)
          end
        end
      end
    end
  end
end
