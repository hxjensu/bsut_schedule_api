# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :semesters do
      add_unique_constraint [:start_year, :end_year, :number],
        name: :idx_semesters_unique_period
    end
  end
end
