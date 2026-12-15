# frozen_string_literal: true

ROM::SQL.migration do
  up do
    # Generation snapshots read several related tables in separate queries.
    # The placement lock freezes all snapshot inputs; the preference lock keeps
    # teacher wish approval/context updates atomic with those reads.
    run <<~SQL
      CREATE OR REPLACE FUNCTION lock_teacher_preference_context() RETURNS trigger
      LANGUAGE plpgsql AS $$
      BEGIN
        PERFORM pg_advisory_xact_lock(1835625579, 1);
        PERFORM pg_advisory_xact_lock(1835625582, 1);
        RETURN NULL;
      END;
      $$
    SQL

    %w[
      teachers
      rooms
      faculties
      semesters
      student_groups
      assignment_room_references
      schedule_events
      event_teachers
      event_rooms
      event_transfers
      weekday_transfers
      room_reservations
      student_group_semester_periods
      holidays
      teacher_schedule_wishes
    ].each do |table|
      run <<~SQL
        CREATE TRIGGER #{table}_schedule_snapshot_lock
        BEFORE INSERT OR UPDATE OR DELETE ON #{table}
        FOR EACH STATEMENT EXECUTE FUNCTION lock_teacher_preference_context()
      SQL
    end
  end

  down do
    %w[
      teachers
      rooms
      faculties
      semesters
      student_groups
      assignment_room_references
      schedule_events
      event_teachers
      event_rooms
      event_transfers
      weekday_transfers
      room_reservations
      student_group_semester_periods
      holidays
      teacher_schedule_wishes
    ].each do |table|
      run "DROP TRIGGER IF EXISTS #{table}_schedule_snapshot_lock ON #{table}"
    end

    run <<~SQL
      CREATE OR REPLACE FUNCTION lock_teacher_preference_context() RETURNS trigger
      LANGUAGE plpgsql AS $$
      BEGIN
        PERFORM pg_advisory_xact_lock(1835625582, 1);
        RETURN NULL;
      END;
      $$
    SQL
  end
end
