# frozen_string_literal: true

module Map
  module Repos
    class VirtualLayerRepo < Map::DB::Repo
      def all_layers
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type', 'Feature',
                  'id', id,
                  'geometry', ST_AsGeoJSON(geom_4326)::jsonb,
                  'layer_name', layer_name,
                  'properties', properties
                )
              ),
              '[]'::jsonb
            )
          ) AS collection
          FROM virtual_layers
        SQL

        result = virtual_layers.dataset.with_sql(sql).first

        result[:collection]
      end
    end
  end
end
