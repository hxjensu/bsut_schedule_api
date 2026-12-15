# frozen_string_literal: true

module Admin
  module Relations
    class RoomAvialabilities < Admin::DB::Relation
      schema :room_avialabilities, infer: true do 
        associations do 
          belongs_to :room
          belongs_to :aviability_type
        end
      end
    end
  end
end
