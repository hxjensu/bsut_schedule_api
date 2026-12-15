# frozen_string_literal: true

# Two independent changes, bundled because both are needed before the create/edit
# flows can be touched:
#
# 1. room_id becomes nullable — a class can now be created before a room is
#    assigned. schedule_grid.rb's join on rooms must become a LEFT JOIN or every
#    roomless class silently vanishes from every grid/occupancy/notice view (see
#    that file's migration).
#
# 2. event_batch_id ties together every schedule_events row created in ONE
#    creation call (every group in a shared "поточное" lecture, or a lone class).
#    Deleting/editing any one row now finds its siblings via this column instead
#    of relying on same-room/same-time coincidence. The default is volatile
#    (gen_random_uuid()), so Postgres assigns a distinct value to every
#    pre-existing row too, not just new ones — each becomes its own batch of one.
ROM::SQL.migration do
  change do
    alter_table(:schedule_events) do
      set_column_allow_null :room_id
      add_column :event_batch_id, :uuid, null: false, default: Sequel.function(:gen_random_uuid)
      add_index :event_batch_id, name: :idx_schedule_events_batch_id
    end
  end
end
