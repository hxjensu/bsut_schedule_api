# frozen_string_literal: true

module Map
  module Relations
    class MapBuildings < Map::DB::Relation
      schema :map_buildings, infer: true do
        associations do
          has_many :floors
          has_many :map_rooms
          has_many :vertical_transitions
          has_many :virtual_layers
          has_many :floor_edge_collections
          has_many :vertices
          has_many :edges
          has_many :map_room_graph_links
        end

        attribute :geom, Types::Any
        attribute :geom_4326, Types::Any
      end
    end
  end
end
