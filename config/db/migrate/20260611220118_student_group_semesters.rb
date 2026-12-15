# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :student_group_semesters do
      primary_key :id
      column :students_now, Integer, default: 1
      column :duration, Integer, null: false
      foreign_key :semester_id, :semesters, null: false, on_delete: :cascade
      foreign_key :group_id, :student_groups, null: false, on_delete: :cascade
    end
  end
end
