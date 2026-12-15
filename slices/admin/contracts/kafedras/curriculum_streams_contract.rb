# frozen_string_literal: true

module Admin
  module Contracts
    module Kafedras
      class CurriculumStreamsContract < Dry::Validation::Contract
        params do
          required(:kafedra_id).value(:integer)
          required(:semester_id).value(:integer)
          optional(:course).value(:integer)
        end
      end
    end
  end
end
