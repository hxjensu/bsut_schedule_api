# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :weekday_transfers do
      primary_key :id
      foreign_key :student_group_id, :student_groups, null: true, on_delete: :cascade
      foreign_key :created_by_id, :accounts, type: :uuid, null: false, on_delete: :restrict

      column :transfer_date, Date, null: false
      column :follows_weekday, Integer, null: false
      column :reason, String
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      constraint(:weekday_transfers_weekday_check) { follows_weekday >= 1 }
      constraint(:weekday_transfers_weekday_check2) { follows_weekday <= 6 }

      index :transfer_date, name: :ux_weekday_transfers_global, unique: true,
            where: { student_group_id: nil }
      index %i[transfer_date student_group_id], name: :ux_weekday_transfers_group, unique: true,
            where: Sequel.~(student_group_id: nil)
      index :transfer_date
    end
  end
end
