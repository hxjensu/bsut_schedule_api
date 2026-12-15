# frozen_string_literal: true

module Admin
  module Relations
    class Holidays < Admin::DB::Relation
      schema :holidays, infer: true
    end
  end
end
