# frozen_string_literal: true

module Map
  module Repos
    class EdgeRepo < Map::DB::Repo
      def all_edges
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type', 'Feature',
                  'id', id,
                  'geom', ST_AsGeoJSON(geom_4326)::jsonb,
                  'source', source,
                  'target', target,
                  'weight', weight,
                  'reverse_weight', reverse_weight,
                  'properties', properties
                )
              ),
              '[]'::jsonb
            )
          ) AS collection
          FROM edges
        SQL

        result = edges.dataset.with_sql(sql).first

        result[:collection]
      end
    end
  end
end
