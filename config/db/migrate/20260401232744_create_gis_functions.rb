# frozen_string_literal: true

ROM::SQL.migration do
  up do
    run <<~SQL
      CREATE OR REPLACE FUNCTION floor_id_for_level(p_level integer)
      RETURNS bigint
      LANGUAGE sql STABLE
      AS $$
        SELECT id FROM floors 
        WHERE level = p_level 
        LIMIT 1;
      $$;

      CREATE OR REPLACE FUNCTION nearest_vertex(
        p_floor_level integer, p_geom geometry
      )
      RETURNS bigint
      LANGUAGE sql STABLE
      AS $$
        SELECT v.id FROM vertices v
        JOIN floors f ON f.id = v.floor_id
        WHERE f.level = p_floor_level
        ORDER BY v.geom_2d <-> CASE
          WHEN ST_SRID(p_geom) = 3857 THEN ST_Force2D(p_geom)::geometry(Point, 3857)
          WHEN ST_SRID(p_geom) = 4326 THEN ST_Transform(ST_Force2D(p_geom), 3857)::geometry(Point, 3857)
          ELSE ST_Transform(ST_SetSRID(ST_Force2D(p_geom), 4326), 3857)::geometry(Point, 3857)
        END
        LIMIT 1;
      $$;

      CREATE OR REPLACE FUNCTION vertex_for_map_room(p_map_room_id bigint)
      RETURNS bigint
      LANGUAGE sql STABLE
      AS $$
        SELECT vertex_id FROM map_room_graph_links
        WHERE map_room_id = p_map_room_id
        LIMIT 1;
      $$;

      CREATE OR REPLACE FUNCTION shortest_path(
        p_from_vertex bigint, p_to_vertex bigint, p_directed boolean DEFAULT false
      )
      RETURNS TABLE (
        seq integer, path_seq integer, node bigint, edge bigint, cost double precision, 
        agg_cost double precision, floor_from_level integer, floor_to_level integer, 
        geom_4326 geometry(LineString, 4326)
      )
      LANGUAGE plpgsql STABLE
      AS $$
      DECLARE
        v_start_geom geometry;
        v_end_geom geometry;
      BEGIN
        SELECT geom_2d INTO v_start_geom FROM vertices WHERE id = p_from_vertex;
        SELECT geom_2d INTO v_end_geom FROM vertices WHERE id = p_to_vertex;

        IF v_start_geom IS NULL OR v_end_geom IS NULL THEN
          RAISE EXCEPTION 'Start or End vertex not found';
        END IF;

        RETURN QUERY
        WITH route AS (
          SELECT * FROM pgr_dijkstra(
            format('SELECT id, source, target, weight AS cost, reverse_weight AS reverse_cost 
                    FROM edges 
                    WHERE geom_2d && ST_Expand(ST_MakeBox2D(%L::geometry, %L::geometry), 200)', 
                    v_start_geom, v_end_geom),
            p_from_vertex, p_to_vertex, p_directed
          )
        )
        SELECT
          route.seq::integer, route.path_seq::integer, route.node, route.edge, route.cost, route.agg_cost,
          ff.level AS floor_from_level, ft.level AS floor_to_level, e.geom_4326
        FROM route
        LEFT JOIN edges e ON e.id = route.edge
        LEFT JOIN floors ff ON ff.id = e.floor_from_id
        LEFT JOIN floors ft ON ft.id = e.floor_to_id
        ORDER BY route.seq;
      END;
      $$;
    SQL
  end

  down do 
    run <<~SQL
      DROP FUNCTION IF EXISTS shortest_path(bigint, bigint, boolean) CASCADE;
      DROP FUNCTION IF EXISTS vertex_for_map_room(bigint) CASCADE;
      DROP FUNCTION IF EXISTS nearest_vertex(integer, geometry) CASCADE;
      DROP FUNCTION IF EXISTS floor_id_for_level(integer) CASCADE;
    SQL
  end
end