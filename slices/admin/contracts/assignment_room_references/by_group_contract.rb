
# frozen_string_literal: true

module Admin
  module Contracts
    module AssignmentRoomReferences
      class ByGroupContract < Dry::Validation::Contract
        params do
          required(:group_id).value(:integer)
          required(:semester_id).value(:integer)
        end
      end
    end
  end
end
