# frozen_string_literal: true

# schedule_events was purely a recurring weekly pattern (day_of_week + week_type_id).
# A NULL specific_date keeps that meaning; a non-NULL specific_date pins the row to
# one calendar date (exam sessions and other one-off placements). day_of_week stays
# NOT NULL and is derived from specific_date on write so every existing grid query
# that groups by weekday keeps working unchanged.
ROM::SQL.migration do
  change do
    alter_table :schedule_events do
      add_column :specific_date, Date, null: true
      add_index %i[room_id time_slot_id specific_date], name: :idx_schedule_events_date_occupancy
    end
  end
end
