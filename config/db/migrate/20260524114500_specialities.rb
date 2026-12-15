# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :specialities do
      primary_key :id 
      foreign_key :faculty_id, :faculties, null: false, on_delete: :cascade
      column :name, String, null: false
      column :duration_of_study, Integer, null: false

      index :name
    end
  end
end
