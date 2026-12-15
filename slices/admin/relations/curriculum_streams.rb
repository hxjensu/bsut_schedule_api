# frozen_string_literal: true

module Admin
  module Relations
    class CurriculumStreams < Admin::DB::Relation
      schema :curriculum_streams, infer: true do 
        associations do
          belongs_to :student_group_semester, foreign_key: :group_semester_id
          belongs_to :subject
          belongs_to :kafedra
          has_many :study_load_requirements, foreign_key: :stream_id
          
          has_many :teaching_assignments, through: :study_load_requirements
        end
      end
    end
  end
end
