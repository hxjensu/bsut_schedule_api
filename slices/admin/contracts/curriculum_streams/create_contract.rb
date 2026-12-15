# frozen_string_literal: true

module Admin
  module Contracts
    module CurriculumStreams
      class CreateContract < Dry::Validation::Contract
        params do
          required(:curriculum_stream).hash do
            required(:group_semester_id).value(:integer)
            required(:subject_id).value(:integer)
            required(:kafedra_id).value(:integer)
            required(:course).value(:integer)
          end
        end
      end
    end
  end
end
