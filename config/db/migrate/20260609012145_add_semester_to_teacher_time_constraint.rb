# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    alter_table :teacher_time_constraints do
      add_foreign_key :semester_id, :semesters, null: false, on_delete: :cascade
    end
  end
end
