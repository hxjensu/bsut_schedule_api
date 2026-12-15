# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :room_reservations do
      primary_key :id
      foreign_key :room_id,       :rooms,      null: false, on_delete: :cascade
      foreign_key :teacher_id,    :teachers,   null: false, on_delete: :cascade
      foreign_key :time_slot_id,  :time_slots, null: false, on_delete: :cascade
      foreign_key :created_by_id, :accounts,   type: :uuid, null: false, on_delete: :restrict

      column :reserved_date, Date, null: false
      column :purpose, String
      column :status, String, null: false, default: "active"
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      constraint(:room_reservations_status_check) { status =~ %w[active cancelled] }

      index %i[room_id reserved_date time_slot_id],
            name: :ux_room_reservations_slot, unique: true,
            where: { status: "active" }
      index :reserved_date
    end
  end
end
