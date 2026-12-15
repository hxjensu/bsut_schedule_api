# frozen_string_literal: true

module Admin
  module Contracts
    module Views
      class TeacherSemesterContract < Dry::Validation::Contract
        params do
          optional(:teacher_id).filled(:integer)
          optional(:semester_id).filled(:integer)
        end
      end
    end
  end
end
