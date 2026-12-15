# frozen_string_literal: true

module Admin
  module Contracts
    module TeacherTimeConstraints
      class CreateContract < Dry::Validation::Contract
        params do
          required(:teacher_time_constraint).hash do
            required(:teacher_id).value(:integer, gt?: 0)
            required(:time_slot_id).value(:integer, gt?: 0)
            required(:week_type_id).value(:integer, gt?: 0)
            required(:day_of_week).value(:integer, included_in?: 1..6)
            required(:semester_id).value(:integer, gt?: 0)
            optional(:is_available).maybe(:bool)
          end
        end
      end
    end
  end
end
