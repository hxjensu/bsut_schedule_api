# frozen_string_literal: true

module Admin
  module Contracts
    module TeacherTimeConstraints
      class IndexContract < Dry::Validation::Contract
        params do
          required(:teacher_id).value(:integer, gt?: 0)
          required(:semester_id).value(:integer, gt?: 0)
        end
      end
    end
  end
end
