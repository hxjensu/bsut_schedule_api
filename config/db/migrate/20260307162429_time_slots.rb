# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :time_slots do 
      primary_key :id

      column :call_number, Integer
      column :start_time, Time, null: false
      column :end_time, Time, null: false
    end
  end
end
