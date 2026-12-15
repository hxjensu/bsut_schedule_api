# frozen_string_literal: true

module Admin
  module Contracts
    module AssignmentRoomReferences
      class DestroyContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
        end
      end
    end
  end
end
