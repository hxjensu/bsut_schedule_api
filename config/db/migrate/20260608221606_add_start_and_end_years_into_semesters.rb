# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    alter_table :semesters do
      add_column :start_year, Integer, null: false
      add_column :end_year, Integer, null: false
    end
  end
end
