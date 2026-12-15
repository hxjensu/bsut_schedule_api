# frozen_string_literal: true

module Admin
  module Relations
    class Kafedras < Admin::DB::Relation
      schema :kafedras, infer: true do
        associations do
          belongs_to :faculty

          has_many :teacher_on_kafedras
          has_many :teachers, through: :teacher_on_kafedras
        end
      end

      def search(query)
        text = query.to_s.strip
        escaped = text.gsub("\\", "\\\\").gsub("%", "\\%").gsub("_", "\\_")
        pattern = "%#{escaped}%"
        where(
          Sequel.ilike(:name, pattern) |
          Sequel.ilike(:short_name, pattern) |
          Sequel.lit("COALESCE(name, '') % ? OR COALESCE(short_name, '') % ?", text, text)
        ).order(
          Sequel.lit("GREATEST(similarity(COALESCE(name, ''), ?), similarity(COALESCE(short_name, ''), ?)) DESC", text, text)
        )
      end
    end
  end
end
