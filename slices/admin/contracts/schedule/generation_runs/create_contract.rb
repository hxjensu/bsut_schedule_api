# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      module GenerationRuns
        class CreateContract < Dry::Validation::Contract
          params do
            required(:schedule_generation_run).hash do
              required(:scope_type).filled(:string, included_in?: %w[faculty university])
              optional(:faculty_id).maybe(:integer, gt?: 0)
              required(:semester_id).filled(:integer, gt?: 0)
            end
          end

          rule(:schedule_generation_run) do
            type = value[:scope_type]
            faculty_id = value[:faculty_id]
            if type == "faculty" && faculty_id.nil?
              key([:schedule_generation_run, :faculty_id]).failure("is required for faculty scope")
            elsif type == "university" && !faculty_id.nil?
              key([:schedule_generation_run, :faculty_id]).failure("must be omitted for university scope")
            end
          end
        end
      end
    end
  end
end
