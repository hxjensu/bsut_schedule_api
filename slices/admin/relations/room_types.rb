# frozen_string_literal: true

module Admin
  module Relations
    class RoomTypes < Admin::DB::Relation
      schema :room_types, infer: true do 
        associations do 
          belongs_to :activity_type

          has_many :rooms
        end
      end
      use :pagination
      per_page 5
    end
  end
end
