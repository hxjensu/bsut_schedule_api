# frozen_string_literal: true

module Portal
  module Relations
    class StudentGroupSemesters < Portal::DB::Relation
      schema :student_group_semesters, infer: true
      auto_struct true
    end
  end
end
