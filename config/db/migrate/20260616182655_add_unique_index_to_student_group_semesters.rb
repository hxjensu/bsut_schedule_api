# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :student_group_semesters do
      add_unique_constraint [:group_id, :semester_id],
        name: :idx_student_group_semesters_unique
    end
  end
end
