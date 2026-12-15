# frozen_string_literal: true

module Map
  module Relations
    class Vertices < Map::DB::Relation
      schema :vertices, infer: true do
        associations do
          belongs_to :map_building
          belongs_to :floor
        end

        attribute :geom, Types::Any
        attribute :geom_2d, Types::Any
        attribute :geom_4326, Types::Any
      end
    end
  end
end
