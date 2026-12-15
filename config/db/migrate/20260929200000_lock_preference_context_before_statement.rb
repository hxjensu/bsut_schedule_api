# frozen_string_literal: true

ROM::SQL.migration do
  up do
    run <<~SQL
      CREATE OR REPLACE FUNCTION lock_teacher_preference_context() RETURNS trigger
      LANGUAGE plpgsql AS $$
      BEGIN
        PERFORM pg_advisory_xact_lock(1835625582, 1);
        RETURN NULL;
      END;
      $$
    SQL

    %w[
      teacher_time_constraints
      study_load_requirements
      teaching_assignments
      teacher_on_kafedras
      curriculum_streams
      student_group_semesters
      subjects
      activity_types
      time_slots
      week_types
    ].each do |table|
      run "DROP TRIGGER #{table}_preference_context_lock ON #{table}"
      run <<~SQL
        CREATE TRIGGER #{table}_preference_context_lock
        BEFORE INSERT OR UPDATE OR DELETE ON #{table}
        FOR EACH STATEMENT EXECUTE FUNCTION lock_teacher_preference_context()
      SQL
    end
  end

  down do
    run <<~SQL
      CREATE OR REPLACE FUNCTION lock_teacher_preference_context() RETURNS trigger
      LANGUAGE plpgsql AS $$
      BEGIN
        PERFORM pg_advisory_xact_lock(1835625582, 1);
        IF TG_OP = 'DELETE' THEN
          RETURN OLD;
        END IF;
        RETURN NEW;
      END;
      $$
    SQL

    %w[
      teacher_time_constraints
      study_load_requirements
      teaching_assignments
      teacher_on_kafedras
      curriculum_streams
      student_group_semesters
      subjects
      activity_types
      time_slots
      week_types
    ].each do |table|
      run "DROP TRIGGER #{table}_preference_context_lock ON #{table}"
      run <<~SQL
        CREATE TRIGGER #{table}_preference_context_lock
        BEFORE INSERT OR UPDATE OR DELETE ON #{table}
        FOR EACH ROW EXECUTE FUNCTION lock_teacher_preference_context()
      SQL
    end
  end
end
