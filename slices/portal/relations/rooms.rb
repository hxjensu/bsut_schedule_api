# frozen_string_literal: true

module Portal
  module Relations
    class Rooms < Portal::DB::Relation
      schema :rooms, infer: true do
        associations do
          belongs_to :room_type
          belongs_to :building

          has_many :schedule_events
        end
      end

      auto_struct true
    end
  end
end
