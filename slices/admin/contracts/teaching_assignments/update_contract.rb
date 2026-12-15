# frozen_string_literal: true

module Admin
  module Contracts
    module TeachingAssignments
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:teaching_assignment).hash do
            optional(:load_requirement_id).value(:integer)
            optional(:teacher_on_kafedra_id).value(:integer)
          end
        end
      end
    end
  end
end
