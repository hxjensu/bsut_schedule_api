
# frozen_string_literal: true

module Admin
  module Contracts
    module AssignmentRoomReferences
      class ByKafedraContract < Dry::Validation::Contract
        params do
          required(:kafedra_id).value(:integer)
          required(:semester_id).value(:integer)
        end
      end
    end
  end
end
