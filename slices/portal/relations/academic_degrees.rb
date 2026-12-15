# frozen_string_literal: true

module Portal
  module Relations
    class AcademicDegrees < Portal::DB::Relation
      schema :academic_degrees, infer: true
      auto_struct true
    end
  end
end
