# frozen_string_literal: true

module Map
  module Repos
    class MapBuildingsRepo < Map::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk
      def all_buildings
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type',       'Feature',
                  'id',         map_buildings.id,
                  'geometry',   ST_AsGeoJSON(map_buildings.geom_4326)::jsonb,
                  'properties', jsonb_build_object(
                    'name', building_types.name,
                    'number', buildings.number,
                    'code', map_buildings.code
                  )
                )
              ),
              '[]'::jsonb
            )
          ) AS collection
          FROM buildings
          JOIN map_buildings ON map_buildings.building_id = buildings.id
          JOIN building_types ON buildings.building_type_id = building_types.id
        SQL

        result = map_buildings.dataset.with_sql(sql).first

        result[:collection]
      end
    end
  end
end
