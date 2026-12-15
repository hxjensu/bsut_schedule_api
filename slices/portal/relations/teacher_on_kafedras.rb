# frozen_string_literal: true

module Portal
  module Relations
    class TeacherOnKafedras < Portal::DB::Relation
      schema :teacher_on_kafedras, infer: true
      auto_struct true
    end
  end
end
