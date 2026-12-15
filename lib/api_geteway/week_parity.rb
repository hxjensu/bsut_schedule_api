# frozen_string_literal: true

module APIGeteway
  # This module is the ONLY place the even/odd week-parity rule is defined.
  # Portal::Relations::WeekTypes#id_by_time and Admin::Relations::WeekTypes#id_by_time
  # both delegate to `code_for` rather than re-implementing it — changing `code_for`
  # changes the rule everywhere it is used.
  module WeekParity
    module_function

    # ISO day of week: 1=Mon .. 7=Sun.
    def day_of_week(date)
      date.wday.zero? ? 7 : date.wday
    end

    # A continuous alternating cycle anchored to the confirmed teaching week.
    # Explicit calendar entries override the cycle for their individual week.
    REFERENCE_MONDAY = Date.new(2026, 11, 23)

    def code_for(date)
      monday = week_start(date.to_date)
      db = Admin::Slice["relations.week_types"].dataset.db
      row = db[:week_parity_overrides].where(week_start: monday).first
      return row[:code] if row

      anchor = db[:week_parity_anchors].where { week_start <= monday }.reverse_order(:week_start).first
      start = anchor ? anchor[:week_start] : REFERENCE_MONDAY
      code = anchor ? anchor[:code] : "even"
      ((monday - start).to_i / 7).even? ? code : (code == "even" ? "odd" : "even")
    end

    # Week-type codes active on the date: the ISO-week parity code plus "both".
    def codes_for(date)
      [code_for(date), "both"]
    end

    # Period kinds that carry a schedule of their own, separate from the ordinary
    # parity schedule. Each maps to the week_types code of the same name, and to
    # student_group_semester_periods.period_kind of the same name.
    #
    # "semester" is deliberately absent: it is the ordinary period, and inside it
    # the normal even/odd/both schedule applies.
    SPECIAL_PERIOD_KINDS = %w[lecture_week credit_week exam_session].freeze

    # Week-type codes active for a date GIVEN the period it falls in.
    #
    # Inside a lecture week, credit week or exam session the special schedule
    # REPLACES the ordinary one — those weeks do not also run the normal parity
    # timetable, which is the whole point of giving them their own schedule.
    # Outside them, parity applies as usual.
    #
    # `period_kind` is nil when the date falls in no special period.
    def codes_for_period(date, period_kind)
      return [period_kind] if SPECIAL_PERIOD_KINDS.include?(period_kind)

      codes_for(date)
    end

    # Monday of the date's week.
    def week_start(date)
      date - (day_of_week(date) - 1)
    end

    # Sunday of the date's week.
    def week_end(date)
      week_start(date) + 6
    end

    # Descriptor for the calendar week containing `date`.
    # `iso_week` uses the same %W basis as `code_for` — do NOT switch to %V, that
    # would silently change which weeks are even.
    # `is_current` compares this week's Monday against `current_week_start`; it is
    # false when `current_week_start` is nil.
    def week_descriptor(date, current_week_start: nil)
      start_date = week_start(date)
      {
        start_date: start_date,
        end_date: week_end(date),
        parity: code_for(date),
        iso_week: date.strftime("%W").to_i,
        is_current: !current_week_start.nil? && start_date == current_week_start
      }
    end

    # A calendar window of `weeks` consecutive weeks starting from anchor's week.
    def window(anchor, weeks: 2)
      start_date = week_start(anchor)
      end_date   = week_end(anchor + (7 * (weeks - 1)))
      current_week_start = week_start(anchor)

      descriptors = (0...weeks).map do |offset|
        week_descriptor(anchor + (7 * offset), current_week_start: current_week_start)
      end

      { start_date: start_date, end_date: end_date, weeks: descriptors }
    end
  end
end
