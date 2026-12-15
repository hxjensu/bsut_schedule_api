# frozen_string_literal: true

module Map
  module Repos
    class FloorEdgeCollectionRepo < Map::DB::Repo
      def all_floor_edge_collections
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type', 'Feature',
                  'id', id,
                  'geometry', ST_AsGeoJSON(geom_4326)::jsonb,
                  'properties', properties
                )
              ),
              '[]'::jsonb
            )
          ) AS collection
          FROM floor_edge_collections
        SQL

        result = floor_edge_collections.dataset.with_sql(sql).first

        result[:collection]
      end
    end
  end
end
