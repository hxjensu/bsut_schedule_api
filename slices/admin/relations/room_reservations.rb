# frozen_string_literal: true

module Admin
  module Relations
    class RoomReservations < Admin::DB::Relation
      schema :room_reservations, infer: true do
        associations do
          belongs_to :teacher, foreign_key: :teacher_id
          belongs_to :room
          belongs_to :time_slot
        end
      end
    end
  end
end
