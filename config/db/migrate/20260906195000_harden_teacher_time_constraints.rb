# frozen_string_literal: true

ROM::SQL.migration do
  up do
    run <<~SQL
      DELETE FROM teacher_time_constraints older
      USING teacher_time_constraints newer
      WHERE older.id < newer.id
        AND older.teacher_id = newer.teacher_id
        AND older.time_slot_id = newer.time_slot_id
        AND older.week_type_id = newer.week_type_id
        AND older.day_of_week = newer.day_of_week
        AND older.semester_id = newer.semester_id
    SQL

    alter_table :teacher_time_constraints do
      add_unique_constraint %i[teacher_id time_slot_id week_type_id day_of_week semester_id],
        name: :idx_teacher_time_constraints_unique_cell
      add_constraint(:teacher_time_constraints_day_check) { (day_of_week >= 1) & (day_of_week <= 6) }
    end
  end

  down do
    alter_table :teacher_time_constraints do
      drop_constraint :idx_teacher_time_constraints_unique_cell
      drop_constraint :teacher_time_constraints_day_check
    end
  end
end
