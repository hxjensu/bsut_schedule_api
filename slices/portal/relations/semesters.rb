# frozen_string_literal: true

module Portal
  module Relations
    class Semesters < Portal::DB::Relation
      schema :semesters, infer: true
      auto_struct true
    end
  end
end
