# frozen_string_literal: true

module Admin
  module Contracts
    module AssignmentRoomReferences
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:assignment_room_reference).hash do
            optional(:teaching_assignment_id).maybe(:integer)
            optional(:room_id).maybe(:integer)
            optional(:priority_level).maybe(:integer)
          end
        end
      end
    end
  end
end
