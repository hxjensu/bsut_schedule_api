# frozen_string_literal: true

module Admin
  module Contracts
    module Subjects
      class CreateContract < Dry::Validation::Contract
        params do
          required(:subject).hash do
            required(:name).filled(:string, max_size?: 50)
            required(:short_name).filled(:string, max_size?: 50)
          end
        end
      end
    end
  end
end
