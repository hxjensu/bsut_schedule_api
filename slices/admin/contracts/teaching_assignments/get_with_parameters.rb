# frozen_string_literal: true

module Admin
  module Contracts
    module TeachingAssignments
      class GetWithParameters < Dry::Validation::Contract
        params do
          optional(:group_ids).array(:integer)
          optional(:kafedra_ids).array(:integer)
          optional(:semester).filled(:integer)
        end

        rule(:group_ids, :kafedra_ids) do
          unless key?(:group_ids) ^ key?(:kafedra_ids)
            base.failure("Необходимо указать либо только group_ids, либо только kafedra_ids")
          end
        end
      end
    end
  end
end
