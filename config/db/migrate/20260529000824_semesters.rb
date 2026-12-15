# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :semesters do
      primary_key :id
      column :number, Integer, null: false, default: 1
      column :year, Integer, null: false
    end
  end
end
