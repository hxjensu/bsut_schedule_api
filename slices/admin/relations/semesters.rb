# frozen_string_literal: true

module Admin
  module Relations
    class Semesters < Admin::DB::Relation
      schema :semesters, infer: true do 
        associations do
          has_many :student_group_semesters
        end
      end
    end
  end
end
