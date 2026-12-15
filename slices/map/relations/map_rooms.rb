# frozen_string_literal: true

module Map
  module Relations
    class MapRooms < Map::DB::Relation
      schema :map_rooms, infer: true do
        associations do
          belongs_to :map_building
          belongs_to :floor

          has_many :map_room_graph_links
        end

        attribute :geom, Types::Any
        attribute :geom_4326, Types::Any
        attribute :centroid, Types::Any
        attribute :centroid_4326, Types::Any
      end
    end
  end
end
