# frozen_string_literal: true

module Admin
  module Contracts
    module Teachers
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:teacher).hash do
            optional(:post_id).value(:integer)
            optional(:academic_degree_id).value(:integer)
            optional(:academic_title_id).value(:integer)
            optional(:first_name).filled(:string)
            optional(:middle_name).filled(:string)
            optional(:last_name).filled(:string)
            optional(:sovmestitel).maybe(:integer)
          end
        end
      end
    end
  end
end
