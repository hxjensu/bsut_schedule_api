# frozen_string_literal: true

module Map
  module Relations
    class FloorEdgeCollections < Map::DB::Relation
      schema :floor_edge_collections, infer: true do
        associations do
          belongs_to :map_building
          belongs_to :floor
        end

        attribute :geom, Types::Any
        attribute :geom_4326, Types::Any
      end
    end
  end
end
