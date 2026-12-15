# frozen_string_literal: true

module Admin
  module Contracts
    module StudyLoadRequirements
      class ReplaceAssignmentsContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:assignment).hash do
            required(:teacher_on_kafedra_ids).array(:integer)
            required(:room_ids).array(:integer)
          end
        end

        rule(assignment: :teacher_on_kafedra_ids) do
          key.failure("too many teachers") if Array(value).uniq.length > 20
        end

        rule(assignment: :room_ids) do
          key.failure("too many rooms") if Array(value).uniq.length > 20
        end

        rule(:assignment) do
          data = value || {}
          if Array(data[:teacher_on_kafedra_ids]).empty? && Array(data[:room_ids]).any?
            key.failure("rooms require at least one teacher")
          end
        end
      end
    end
  end
end
