# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :event_transfers do
      primary_key :id
      foreign_key :schedule_event_id, :schedule_events, null: false, on_delete: :cascade
      foreign_key :new_time_slot_id, :time_slots, null: true, on_delete: :restrict
      foreign_key :new_room_id, :rooms, null: true, on_delete: :restrict
      foreign_key :created_by_id, :accounts, type: :uuid, null: false, on_delete: :restrict

      column :original_date, Date, null: false
      column :transfer_type, String, null: false
      column :new_date, Date
      column :reason, String
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      constraint(:event_transfers_type_check) { transfer_type =~ %w[moved cancelled] }
      check("(transfer_type = 'cancelled' AND new_date IS NULL AND new_time_slot_id IS NULL) " \
            "OR (transfer_type = 'moved' AND new_date IS NOT NULL)")

      index %i[schedule_event_id original_date], name: :ux_event_transfers_occurrence, unique: true
    end
  end
end
