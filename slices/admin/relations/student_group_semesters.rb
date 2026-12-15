# frozen_string_literal: true

module Admin
  module Relations
    class StudentGroupSemesters < Admin::DB::Relation
      schema :student_group_semesters, infer: true do 
        associations do 
          belongs_to :student_group, foreign_key: :group_id
          belongs_to :semester

          has_many :curriculum_streams
        end
      end
      use :pagination
      per_page 20
    end
  end
end
