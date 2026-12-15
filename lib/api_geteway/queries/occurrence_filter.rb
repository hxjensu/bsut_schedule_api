# frozen_string_literal: true

require "api_geteway/week_parity"

module APIGeteway
  module Queries
    # schedule_events rows come in two kinds:
    #   specific_date IS NULL  — a recurring weekly template (day_of_week + week_type_id)
    #   specific_date = D      — a one-off occurrence pinned to calendar date D
    #
    # Occupancy checks must compare the two kinds against each other, not just match
    # on day_of_week, or a one-off exam would look like it occupies every occurrence
    # of that weekday.
    module OccurrenceFilter
      module_function

      # Sequel condition selecting the rows that occupy the placement being planned.
      #
      # specific_date nil — planning a recurring template. Collides with recurring rows
      #   on the same weekday and week type, and (conservatively, ignoring parity) with
      #   any one-off row already sitting on that weekday.
      #
      # specific_date set — planning a one-off. Collides with one-off rows on the same
      #   date, and with recurring rows on that weekday whose week-type code is active
      #   for the date's ISO-week parity.
      def condition(day_of_week:, week_type_id:, specific_date: nil)
        events = Sequel[:schedule_events]
        return recurring_condition(events, day_of_week, week_type_id) if specific_date.nil?

        date = to_date(specific_date)
        Sequel.|(
          { events[:specific_date] => date },
          Sequel.&(
            { events[:specific_date] => nil, events[:day_of_week] => APIGeteway::WeekParity.day_of_week(date) },
            week_type_code_in(APIGeteway::WeekParity.codes_for(date))
          )
        )
      end

      def recurring_condition(events, day_of_week, week_type_id)
        Sequel.&(
          { events[:day_of_week] => day_of_week },
          Sequel.|(
            { events[:specific_date] => nil, events[:week_type_id] => week_type_id },
            Sequel.~(events[:specific_date] => nil)
          )
        )
      end

      def week_type_code_in(codes)
        Sequel.lit("schedule_events.week_type_id IN (SELECT id FROM week_types WHERE code IN ?)", codes)
      end

      def to_date(value)
        value.is_a?(Date) ? value : Date.parse(value.to_s)
      end
    end
  end
end
