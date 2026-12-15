# frozen_string_literal: true

module Admin
  module Relations
    class BuildingTypes < Admin::DB::Relation
      schema :building_types, infer: true do 
        associations do
          has_many :buildings
        end
      end
    end
  end
end
