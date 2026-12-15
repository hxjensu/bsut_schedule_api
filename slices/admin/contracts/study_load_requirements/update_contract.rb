# frozen_string_literal: true

module Admin
  module Contracts
    module StudyLoadRequirements
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:study_load_requirement).hash do
            optional(:stream_id).value(:integer)
            optional(:subject_id).value(:integer)
            optional(:activity_type_id).value(:integer)
            optional(:hours_per_event).maybe(:integer)
            optional(:hours_assigned).maybe(:integer)
            optional(:requires_consecutive_pairs).maybe(:bool)
            optional(:split_strategy).maybe(:string)
          end
        end
      end
    end
  end
end
