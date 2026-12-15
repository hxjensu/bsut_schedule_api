# frozen_string_literal: true

module Map
  module Repos
    class FloorRepo < Map::DB::Repo
      def all_floors
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type', 'Feature',
                  'id', id,
                  'level', level
                )
              ),
              '[]'::jsonb
            )
          ) AS collection
          FROM floors
        SQL

        result = floors.dataset.with_sql(sql).first

        result[:collection]
      end
    end
  end
end
