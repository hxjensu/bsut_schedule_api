# frozen_string_literal: true

module Admin
  module Contracts
    module CurriculumStreams
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:curriculum_stream).hash do
            optional(:group_semester_id).value(:integer)
            optional(:subject_id).value(:integer)
            optional(:kafedra_id).value(:integer)
            optional(:course).value(:integer)
          end
        end
      end
    end
  end
end
