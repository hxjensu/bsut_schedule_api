# frozen_string_literal: true

module Admin
  module Relations
    class StudyLoadRequirements < Admin::DB::Relation
      schema :study_load_requirements, infer: true do 
        associations do 
          belongs_to :curriculum_stream, foreign_key: :stream_id
          belongs_to :activity_type, foreign_key: :activity_type_id          
          has_many :teaching_assignments, foreign_key: :load_requirement_id
          has_many :teacher_on_kafedras, through: :teaching_assignments
        end
      end
    end
  end
end
