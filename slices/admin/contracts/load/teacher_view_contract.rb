# frozen_string_literal: true

module Admin
  module Contracts
    module Load
      class TeacherViewContract < Dry::Validation::Contract
        params do
          required(:teacher_id).filled(:integer)
          optional(:semester_id).filled(:integer)
        end
      end
    end
  end
end
