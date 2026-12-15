# frozen_string_literal: true

module Portal
  module Relations
    class TimeSlots < Portal::DB::Relation
      schema :time_slots, infer: true do
        associations do
          has_many :schedule_events
        end
      end

      auto_struct true

      # Returns the time_slot whose class hours contain 'at' (matching time-of-day only).
      def current_slot(at)
        t = at.is_a?(String) ? at : at.strftime('%H:%M:%S')
        where { (start_time.cast(:time) <= t) & (end_time.cast(:time) >= t) }
          .limit(1).one
      end

      def current_at(time)
        where { (start_time <= time) & (end_time >= time) }.limit(1)
      end

      def next_after(time)
        where { start_time > time }.order(:start_time).limit(1)
      end

      def current_or_next(time)
        where { end_time >= time }.order(:start_time).limit(1)
      end

      def upcoming(time, limit: 2)
        t = time.is_a?(String) ? time : time.strftime('%H:%M:%S')
        where { end_time.cast(:time) >= t }.order(:start_time).limit(limit)
      end
    end
  end
end
