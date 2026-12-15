# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :student_groups do
      primary_key :id
      foreign_key :faculty_id, :faculties

      column :name, String, size: 50, null: false
      column :students_now, Integer, default: 0
      column :year_of_admission, Date
    end
  end
end
