# frozen_string_literal: true

module Portal
  module Relations
    class Kafedras < Portal::DB::Relation
      schema :kafedras, infer: true do
        associations do
          belongs_to :faculty

          has_many :teacher_on_kafedras
          has_many :teachers, through: :teacher_on_kafedras
        end
      end

      auto_struct true

      def search(query)
        where(Sequel.lit("(name || ' ' || short_name) % ?", query))
          .order(Sequel.lit("similarity(name || ' ' || short_name, ?) DESC", query))
      end
    end
  end
end
