# frozen_string_literal: true

module Admin
  module Serializers
    class CurriculumStreamSerializer < Admin::Serializer
      set_type :curriculum_stream

      attributes :course, :group_semester_id

      belongs_to :student_group_semester,
                 serializer: Admin::Serializers::StudentGroupSemesterSerializer,
                 id_method_name: :group_semester_id

      belongs_to :kafedra, serializer: Admin::Serializers::KafedraSerializer
      belongs_to :subject, serializer: Admin::Serializers::SubjectSerializer
      has_many :study_load_requirements, serializer: Admin::Serializers::StudyLoadRequirementSerializer
    end
  end
end
