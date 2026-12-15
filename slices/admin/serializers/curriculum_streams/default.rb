# frozen_string_literal: true

module Admin
  module Serializers
    module CurriculumStreams
      class Default
        def call(streams)
          options = {
            include: %w[kafedra subject study_load_requirements study_load_requirements.activity_type]
          }
          Admin::Serializers::CurriculumStreamSerializer.new(streams, options).serializable_hash.to_json
        end
      end
    end
  end
end