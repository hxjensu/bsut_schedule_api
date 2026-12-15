# frozen_string_literal: true

module Admin
  module Contracts
    module TeachingAssignments
      class CreateContract < Dry::Validation::Contract
        params do
          required(:teaching_assignment).hash do
            required(:load_requirement_id).value(:integer)
            required(:teacher_on_kafedra_id).value(:integer)
          end
        end
      end
    end
  end
end
