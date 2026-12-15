# frozen_string_literal: true

module APIGeteway
  module Calendar
    # Moscow wall-clock helpers for date-resolved schedule endpoints.
    #
    # Russia abolished daylight-saving time in 2011, so Moscow Standard Time (MSK)
    # has been a fixed UTC+3 ever since — there is no DST transition to account for.
    # A literal offset is therefore correct (not just convenient) and lets us avoid
    # pulling a tzdata gem (e.g. `tzinfo`) into the Gemfile just to answer "what is
    # today in Moscow".
    module Clock
      module_function

      MOSCOW_OFFSET = "+03:00"

      # Current wall-clock Time in Moscow.
      def now
        Time.now.getlocal(MOSCOW_OFFSET)
      end

      # Today's Date in Moscow.
      def today
        now.to_date
      end

      # Resolves an optional ?date= query param to a Date.
      # nil or a blank string -> today. Otherwise parses the param as a date.
      # Malformed input raises ArgumentError — callers are expected to rescue it
      # and turn it into a 422, matching the existing parse_datetime action shape.
      def anchor(param)
        return today if param.nil? || param.to_s.strip.empty?

        Date.parse(param.to_s)
      end
    end
  end
end
