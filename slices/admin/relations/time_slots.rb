# frozen_string_literal: true

module Admin
  module Relations
    class TimeSlots < Admin::DB::Relation
      schema :time_slots, infer: true do 
        associations do 
          has_many :schedule_events
        end
      end
      def current_at(time)
        where { (start_time <= time) & (end_time >= time) }
          .limit(1)
      end

      def next_after(time)
        where { start_time > time }
          .order(:start_time)
          .limit(1)
      end

      def current_or_next(time)
        where { end_time >= time }
          .order(:start_time)
          .limit(1)
      end

      def upcoming(time, limit: 2)
        t = time.is_a?(String) ? time : time.strftime('%H:%M:%S')
        where { end_time.cast(:time) >= t }
          .order(:start_time)
          .limit(limit)
      end
    end
  end
end
