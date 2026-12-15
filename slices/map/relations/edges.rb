# frozen_string_literal: true

module Map
  module Relations
    class Edges < Map::DB::Relation
      schema :edges, infer: true do
        associations do
          belongs_to :map_building
          belongs_to :floor
          belongs_to :vertices
        end

        attribute :geom, Types::Any
        attribute :geom_2d, Types::Any
        attribute :geom_4326, Types::Any
      end
    end
  end
end
