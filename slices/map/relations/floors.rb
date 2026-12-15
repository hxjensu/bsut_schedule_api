# frozen_string_literal: true

module Map
  module Relations
    class Floors < Map::DB::Relation
      schema :floors, infer: true do
        associations do
          belongs_to :map_building

          has_many :map_rooms
          has_many :vertical_transitions
          has_many :floor_edge_collections
          has_many :virtual_layers
          has_many :edges
          has_many :vertices
          has_many :map_room_graph_links
        end
      end
    end
  end
end
