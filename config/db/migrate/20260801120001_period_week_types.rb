# frozen_string_literal: true

# Two things, both about week_types.
#
# 1. The reference rows had `name` and `code` mismatched — id 2 was name "both"
#    with code "even", id 4 was name "even" with code "both". Every UI renders
#    `name`, so a class running every week displayed as "even". Codes are what
#    the engine matches on and are correct, so names are brought into line with
#    them and given Russian labels.
#
# 2. Lecture weeks, credit weeks and exam sessions run a schedule of their own,
#    separate from the ordinary parity schedule. They get their own week_type
#    codes; occurrence resolution swaps the active code set when a date falls
#    inside one of those periods (see APIGeteway::WeekParity.codes_for_period).
#    Their DURATION is the period's start_date/end_date in
#    student_group_semester_periods, which already exists — nothing new there.
#
# The codes deliberately match student_group_semester_periods.period_kind
# one-for-one, so a period maps to its week-type code by name alone.
#
# Names are kept under 20 characters because week_types.name is varchar(20) and
# the materialized view mv_teacher_time_constraints selects that column, so
# Postgres refuses to widen it without dropping and recreating the view — not
# worth the risk for a display label. Hence "Экз. сессия" rather than the full
# "Экзаменационная сессия"; the frontend can render a longer label from `code`.
ROM::SQL.migration do
  up do
    # Names corrected to match the codes the engine actually matches on.
    run <<~SQL
      UPDATE week_types SET name = 'Чётная'         WHERE code = 'even';
      UPDATE week_types SET name = 'Нечётная'       WHERE code = 'odd';
      UPDATE week_types SET name = 'Каждую неделю'  WHERE code = 'both';
    SQL

    # Period-specific schedules. INSERT ... WHERE NOT EXISTS keeps this
    # re-runnable and avoids assuming the codes are absent.
    run <<~SQL
      INSERT INTO week_types (name, code)
      SELECT v.name, v.code
      FROM (VALUES
        ('Лекционная неделя', 'lecture_week'),
        ('Зачётная неделя',   'credit_week'),
        ('Экз. сессия',       'exam_session')
      ) AS v(name, code)
      WHERE NOT EXISTS (SELECT 1 FROM week_types wt WHERE wt.code = v.code);
    SQL

    # Leftover development rows. Only ones with no schedule_events referencing
    # them are removed — 'test' and 'test2026' still carry events and are left
    # alone rather than cascading a delete through real rows.
    run <<~SQL
      DELETE FROM week_types wt
      WHERE wt.code NOT IN ('even', 'odd', 'both', 'lecture_week', 'credit_week', 'exam_session')
        AND NOT EXISTS (SELECT 1 FROM schedule_events se WHERE se.week_type_id = wt.id)
        AND NOT EXISTS (SELECT 1 FROM teacher_time_constraints t WHERE t.week_type_id = wt.id);
    SQL
  end

  down do
    run "DELETE FROM week_types WHERE code IN ('lecture_week', 'credit_week', 'exam_session')"
  end
end
