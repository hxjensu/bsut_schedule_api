# frozen_string_literal: true

module Admin
  module Contracts
    module Me
      # Same shape as Teachers::ScheduleContract minus `teacher_id` — this
      # self-service endpoint derives the teacher from the JWT, never from params.
      class ScheduleContract < Dry::Validation::Contract
        params do
          required(:semester_id).value(:integer)
        end
      end
    end
  end
end
