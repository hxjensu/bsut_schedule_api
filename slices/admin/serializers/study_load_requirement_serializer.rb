# frozen_string_literal: true

module Admin
  module Serializers
    class StudyLoadRequirementSerializer < Admin::Serializer
      set_type :load_requirement

      attributes :hours_per_event, :hours_assigned, :split_strategy, :requires_consecutive_pairs

      belongs_to :activity_type, serializer: Admin::Serializers::ActivityTypeSerializer
      belongs_to :curriculum_stream, serializer: Admin::Serializers::CurriculumStreamSerializer, id_method_name: :stream_id
      # A Proc (not a bare class ref) forces jsonapi-serializer's dynamic relationship-
      # linkage path (fetch the loaded association, map #id on each item) instead of its
      # default static path, which calls a "#{name}_ids" method on this record that ROM
      # structs never define. lazy_load_data: true additionally skips that computation
      # altogether unless this relationship is explicitly in the render's `include` list
      # — this serializer is shared by call sites that never combine teaching_assignments
      # at all (e.g. CurriculumStreamPresenter's graph), which would otherwise crash with
      # ROM::Struct::MissingAttribute for not having loaded an association nobody asked for.
      has_many :teaching_assignments, serializer: ->(*) { Admin::Serializers::TeachingAssignmentSerializer },
                                       lazy_load_data: true
    end
  end
end