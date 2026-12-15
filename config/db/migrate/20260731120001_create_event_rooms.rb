# frozen_string_literal: true

# A class can occupy more than one room at once (a stream lecture split across two
# halls, a lab running in a room plus its prep room).
#
# `schedule_events.room_id` stays exactly as it is — the PRIMARY room — so every
# existing query, conflict check, occupancy read and `event_transfers.new_room_id`
# keeps working untouched against a single scalar column. This table holds only the
# ADDITIONAL rooms. Readers that care about "is this room busy" (room occupancy,
# double-booking detection) consult both; everything else keeps seeing the primary.
#
# No backfill: an event with no rows here means exactly what it meant before —
# one room, the primary one.
ROM::SQL.migration do
  change do
    create_table :event_rooms do
      primary_key :id
      foreign_key :event_id, :schedule_events, null: false, on_delete: :cascade
      foreign_key :room_id,  :rooms,           null: false, on_delete: :restrict

      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      # One row per (event, room). The primary room living in schedule_events.room_id
      # is NOT protected by this index, so the application layer rejects adding the
      # primary room again as an "additional" one.
      index %i[event_id room_id], name: :ux_event_rooms_pair, unique: true
      index :room_id, name: :idx_event_rooms_room
    end
  end
end
