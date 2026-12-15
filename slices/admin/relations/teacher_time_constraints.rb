# frozen_string_literal: true

module Admin
  module Relations
    class TeacherTimeConstraints < Admin::DB::Relation
      schema :teacher_time_constraints, infer: true
    end
  end
end
