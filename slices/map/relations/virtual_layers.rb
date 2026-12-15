# frozen_string_literal: true

module Map
  module Relations
    class VirtualLayers < Map::DB::Relation
      schema :virtual_layers, infer: true do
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
