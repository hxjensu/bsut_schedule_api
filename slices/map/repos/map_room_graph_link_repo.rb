# frozen_string_literal: true

module Map
  module Repos
    class MapRoomGraphLinkRepo < Map::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk
      def all_links
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type',       'Feature',
                  'geometry',   ST_AsGeoJSON(vertices.geom_4326)::jsonb,
                  'properties', jsonb_build_object(
                    'floor', floors.level,
                    'room', map_rooms.id
                  )
                )
              ),
              '[]'::jsonb
            )
          ) AS collection
          FROM map_room_graph_links
          JOIN map_rooms ON map_rooms.id = map_room_graph_links.map_room_id
          JOIN vertices ON vertices.id = map_room_graph_links.vertex_id
          JOIN floors ON floors.id = map_rooms.floor_id
        SQL

        result = map_room_graph_links.dataset.with_sql(sql).first

        result[:collection]
      end
    end
  end
end
