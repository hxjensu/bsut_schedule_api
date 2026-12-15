# frozen_string_literal: true

module Admin
  module Contracts
    module Me
      # Same shape as Load::TeacherViewContract minus `teacher_id` — this
      # self-service endpoint derives the teacher from the JWT, never from params.
      class LoadContract < Dry::Validation::Contract
        params do
          optional(:semester_id).filled(:integer)
        end
      end
    end
  end
end
