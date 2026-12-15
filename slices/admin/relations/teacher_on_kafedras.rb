# frozen_string_literal: true

module Admin
  module Relations
    class TeacherOnKafedras < Admin::DB::Relation
      schema :teacher_on_kafedras, infer: true do 
        associations do 
          belongs_to :teacher, as: :teacher, foreign_key: :teacher_id
          belongs_to :kafedra, as: :kafedra, foreign_key: :kafedra_id

          has_many :teaching_assignments, foreign_key: :teacher_on_kafedra_id
          has_many :study_load_requirements, through: :teaching_assignments
          has_many :curriculum_streams, through: :study_load_requirements
        end
      end

      def by_kafedra(kafedra_id)
          where(kafedra_id: kafedra_id)
        end

        def by_teacher(teacher_id)
          where(teacher_id: teacher_id)
        end
    end
  end
end
