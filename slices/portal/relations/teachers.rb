# frozen_string_literal: true

module Portal
  module Relations
    class Teachers < Portal::DB::Relation
      schema :teachers, infer: true do
        associations do
          belongs_to :post
          belongs_to :academic_degree
          belongs_to :academic_title

          has_many :teacher_on_kafedras
          has_many :kafedras, through: :teacher_on_kafedras
        end
      end

      auto_struct true

      # COALESCE keeps teachers with NULL middle_name searchable (|| propagates NULL),
      # and the ILIKE arm matches short prefixes that stay below the pg_trgm
      # similarity threshold against a full FIO string.
      def search_by_fio(query)
        fio_sql = "(last_name || ' ' || first_name || ' ' || COALESCE(middle_name, ''))"
        where(Sequel.lit("#{fio_sql} % ? OR #{fio_sql} ILIKE ?", query, "%#{query}%"))
          .order(Sequel.lit("similarity(#{fio_sql}, ?) DESC", query))
      end
    end
  end
end
