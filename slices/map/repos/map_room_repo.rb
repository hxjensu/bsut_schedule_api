# frozen_string_literal: true

module Map
  module Repos
    class MapRoomRepo < Map::DB::Repo
      def all_rooms
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type', 'Feature',
                  'id', id,
                  'geometry', ST_AsGeoJSON(geom_4326)::jsonb,
                  'center', ST_AsGeoJSON(centroid_4326)::jsonb,
                  'properties', properties
                )
              ),
              '[]'::jsonb
            )
          ) AS geojson
          FROM map_rooms
        SQL

        result = map_rooms.dataset.with_sql(sql).first

        result ? result[:geojson] : '{"type": "FeatureCollection", "features": []}'
      end

      def search_by_query(query)
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type', 'Feature',
                  'id', id,
                  'geometry', ST_AsGeoJSON(geom_4326)::jsonb,
                  'center', ST_AsGeoJSON(centroid_4326)::jsonb,
                  'properties', properties
                )
              ), '[]'::jsonb
            )
          ) AS geojson
          FROM map_rooms
          WHERE properties::text ILIKE ?
          LIMIT 10;
        SQL

        search_term = "%#{query}%"
        result = map_rooms.dataset.with_sql(sql, search_term).first
        result ? result[:geojson] : '{"type": "FeatureCollection", "features": []}'
      end

      def route_for_rooms(from_room_id, to_room_id)
        sql = <<~SQL
          WITH start_vertex AS (
            SELECT vertex_for_map_room(?) AS v_id
          ),
          end_vertex AS (
            SELECT vertex_for_map_room(?) AS v_id
          )
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(jsonb_agg(
              jsonb_build_object(
                'type', 'Feature',
                'geometry', ST_AsGeoJSON(sp.geom_4326)::jsonb,
                'properties', jsonb_build_object(
                  'step', sp.seq,
                  'cost', sp.cost,
                  'floor_from', sp.floor_from_level,
                  'floor_to', sp.floor_to_level
                )
              ) ORDER BY sp.seq
            ), '[]'::jsonb)
          ) AS route_geojson
          FROM start_vertex, end_vertex,
          LATERAL shortest_path(start_vertex.v_id, end_vertex.v_id) sp
          WHERE sp.geom_4326 IS NOT NULL;
        SQL

        begin
          result = edges.dataset.with_sql(sql, from_room_id, to_room_id).first
          result ? result[:route_geojson] : '{"type": "FeatureCollection", "features": []}'
        rescue Sequel::DatabaseError => e
          # из твоей PL/pgSQL функции
          return nil if e.message.include?("Start or End vertex not found")
          raise e
        end
      end
    end
  end
end
