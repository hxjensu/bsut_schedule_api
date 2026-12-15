# frozen_string_literal: true

module Portal
  module Relations
    class Specialities < Portal::DB::Relation
      schema :specialities, infer: true
      auto_struct true
    end
  end
end
