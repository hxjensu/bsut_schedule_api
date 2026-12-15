# frozen_string_literal: true

ROM::SQL.migration do
  up do
    run <<~SQL
      CREATE TRIGGER specialities_schedule_snapshot_lock
      BEFORE INSERT OR UPDATE OR DELETE ON specialities
      FOR EACH STATEMENT EXECUTE FUNCTION lock_teacher_preference_context()
    SQL
  end

  down do
    run "DROP TRIGGER IF EXISTS specialities_schedule_snapshot_lock ON specialities"
  end
end
