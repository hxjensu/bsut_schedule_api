# frozen_string_literal: true

ROM::SQL.migration do
  up do
    alter_table :student_group_semesters do
      drop_constraint :student_group_semesters_group_id_fkey
      add_foreign_key [:group_id], :student_groups,
        name: :student_group_semesters_group_id_fkey, null: false, on_delete: :restrict
    end

    alter_table :weekday_transfers do
      drop_constraint :weekday_transfers_student_group_id_fkey
      add_foreign_key [:student_group_id], :student_groups,
        name: :weekday_transfers_student_group_id_fkey, null: true, on_delete: :restrict
    end
  end

  down do
    alter_table :weekday_transfers do
      drop_constraint :weekday_transfers_student_group_id_fkey
      add_foreign_key [:student_group_id], :student_groups,
        name: :weekday_transfers_student_group_id_fkey, null: true, on_delete: :cascade
    end

    alter_table :student_group_semesters do
      drop_constraint :student_group_semesters_group_id_fkey
      add_foreign_key [:group_id], :student_groups,
        name: :student_group_semesters_group_id_fkey, null: false, on_delete: :cascade
    end
  end
end
