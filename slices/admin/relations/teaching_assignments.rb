# frozen_string_literal: true

module Admin
  module Relations
    class TeachingAssignments < Admin::DB::Relation
      schema :teaching_assignments, infer: true do 
        associations do
          belongs_to :study_load_requirement, foreign_key: :load_requirement_id, as: :load_requirement
          belongs_to :teacher_on_kafedra, foreign_key: :teacher_on_kafedra_id

          has_many :assignment_room_references
        end
      end
    end
  end
end
