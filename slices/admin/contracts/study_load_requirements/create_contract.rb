# frozen_string_literal: true

module Admin
  module Contracts
    module StudyLoadRequirements
      class CreateContract < Dry::Validation::Contract
        params do
          required(:study_load_requirement).hash do
            required(:stream_id).value(:integer)
            required(:activity_type_id).value(:integer)
            optional(:hours_per_event).maybe(:integer)
            optional(:requires_consecutive_pairs).maybe(:bool)
            optional(:split_strategy).maybe(:string)
            required(:hours_assigned).value(:integer)
          end
        end
      end
    end
  end
end
