# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroupSemesters
      class CurriculumStreamsContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          optional(:course).value(:integer)
        end
      end
    end
  end
end
