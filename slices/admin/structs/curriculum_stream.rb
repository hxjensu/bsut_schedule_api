# frozen_string_literal: true

module Admin
  module Structs
    class CurriculumStream < Admin::DB::Struct
      # jsonapi-serializer's `has_many :study_load_requirements` builds relationship linkage
      # by calling `record.study_load_requirement_ids`. ROM auto-structs only expose the
      # combined association as an array of child structs — they never synthesize a *_ids
      # convenience reader the way ActiveRecord does. This explicit reader fills that gap.
      #
      # All serializer-feeding repo paths already combine :study_load_requirements
      # (curriculum_stream_repo.rb#aggregate, #aggregate_details, #created_for_load),
      # so the association array is always present when this serializer fires.
      # The guard handles the rare case of a struct loaded without the combine.
      def study_load_requirement_ids
        return [] unless attributes.key?(:study_load_requirements)

        study_load_requirements.map(&:id)
      end
    end
  end
end
