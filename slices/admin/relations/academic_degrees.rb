# frozen_string_literal: true

module Admin
  module Relations
    class AcademicDegrees < Admin::DB::Relation
      schema :academic_degrees, infer: true do 
         associations do 
          has_many :teachers
         end
      end
    end
  end
end
