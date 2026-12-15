# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroupSemesters
      class LoadContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:streams).array(:hash) do
            required(:subject_id).value(:integer)
            required(:kafedra_id).value(:integer)
            required(:course).value(:integer)
            optional(:requirements).array(:hash) do
              required(:activity_type_id).value(:integer)
              optional(:hours_per_event).maybe(:integer)
              optional(:hours_assigned).maybe(:integer)
              optional(:requires_consecutive_pairs).maybe(:bool)
              optional(:split_strategy).maybe(:string)
              # Optional: assign teachers (and their preferred rooms) to this
              # requirement in the same call instead of a separate
              # POST /admin/teaching_assignments + POST /admin/assignment_room_references
              # round trip per teacher.
              optional(:teaching_assignments).array(:hash) do
                required(:teacher_on_kafedra_id).value(:integer)
                optional(:room_references).array(:hash) do
                  required(:room_id).value(:integer)
                  optional(:priority_level).maybe(:integer)
                end
              end
            end
          end
        end

        rule(:streams) do
          key.failure("must not be empty") if value.empty?
        end
      end
    end
  end
end
