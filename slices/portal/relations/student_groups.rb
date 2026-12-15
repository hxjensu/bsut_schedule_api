# frozen_string_literal: true

module Portal
  module Relations
    class StudentGroups < Portal::DB::Relation
      schema :student_groups, infer: true
      auto_struct true
    end
  end
end
