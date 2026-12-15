# frozen_string_literal: true

module Portal
  module Relations
    class AcademicTitles < Portal::DB::Relation
      schema :academic_titles, infer: true
      auto_struct true
    end
  end
end
