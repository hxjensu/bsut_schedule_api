# frozen_string_literal: true

module Admin
  module Relations
    class Subjects < Admin::DB::Relation
      schema :subjects, infer: true

      def search(query)
        where(Sequel.lit("(name || ' ' || short_name) % ?", query))
          .order(Sequel.lit("similarity(name || ' ' || short_name, ?) DESC", query))
      end
    end
  end
end
