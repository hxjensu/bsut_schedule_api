# frozen_string_literal: true

module Map
  module Repos
    class VertexRepo < Map::DB::Repo
      def all_vertices
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type', 'Feature',
                  'id', vertices.id,
                  'floor', floors.level,
                  'geometry', ST_AsGeoJSON(vertices.geom_4326)::jsonb,
                  'coord_hash', vertices.coord_hash
                )
              ),
              '[]'::jsonb
            )
          ) AS collection
          FROM vertices JOIN floors ON vertices.floor_id = floors.id
        SQL

        result = vertices.dataset.with_sql(sql).first

        result[:collection]
      end
    end
  end
end
