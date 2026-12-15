# frozen_string_literal: true

module Admin
  module Relations
    class Buildings < Admin::DB::Relation
      schema :buildings, infer: true do 
        associations do
          belongs_to :building_type

          has_many :rooms
        end
      end
    end
  end
end
