# frozen_string_literal: true

module Admin
  module Relations
    class AcademicTitles < Admin::DB::Relation
      schema :academic_titles, infer: true do 
         associations do 
          has_many :teachers
         end
      end
    end
  end
end
