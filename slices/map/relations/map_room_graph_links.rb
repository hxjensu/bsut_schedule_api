# frozen_string_literal: true

module Map
  module Relations
    class MapRoomGraphLinks < Map::DB::Relation
      schema :map_room_graph_links, infer: true do
        associations do
          belongs_to :map_room
          belongs_to :vertices
        end
      end
    end
  end
end
