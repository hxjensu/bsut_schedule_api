# frozen_string_literal: true

module Admin
  module Contracts
    module AssignmentRoomReferences
      class CreateContract < Dry::Validation::Contract
        params do
          required(:assignment_room_reference).hash do
            required(:teaching_assignment_id).value(:integer)
            required(:room_id).value(:integer)
            optional(:priority_level).value(:integer)
          end
        end
      end
    end
  end
end