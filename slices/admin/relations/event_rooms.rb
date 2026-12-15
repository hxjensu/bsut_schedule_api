# frozen_string_literal: true

module Admin
  module Relations
    class EventRooms < Admin::DB::Relation
      schema :event_rooms, infer: true do
        associations do
          belongs_to :schedule_event, foreign_key: :event_id
          belongs_to :room
        end
      end
    end
  end
end
