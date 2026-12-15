
# frozen_string_literal: true

module Admin
  module Contracts
    module AssignmentRoomReferences
      class WithTeacherContract < Dry::Validation::Contract
        params do
          required(:teacher_id).value(:integer)
          required(:semester_id).value(:integer)
        end
      end
    end
  end
end
