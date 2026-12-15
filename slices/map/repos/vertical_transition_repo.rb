# frozen_string_literal: true

module Map
  module Repos
    class VerticalTransitionRepo < Map::DB::Repo
      def all_transitions
        sql = <<~SQL
          SELECT jsonb_build_object(
            'type', 'FeatureCollection',
            'features', COALESCE(
              jsonb_agg(
                jsonb_build_object(
                  'type', 'Feature',
                  'id', id,
                  'geometry', ST_AsGeoJSON(geom_4326)::jsonb,
                  'transition_type', transition_type,
                  'properties', properties
                )
              ),
              '[]'::jsonb
            )
          ) AS collection
          FROM vertical_transitions
        SQL

        result = vertical_transitions.dataset.with_sql(sql).first

        result[:collection]
      end
    end
  end
end
