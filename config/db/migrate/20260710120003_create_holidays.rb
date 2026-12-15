# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :holidays do
      primary_key :id
      foreign_key :created_by_id, :accounts, type: :uuid, null: false, on_delete: :restrict

      column :holiday_date, Date, null: false
      column :name, String, null: false
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      index :holiday_date, name: :ux_holidays_date, unique: true
    end
  end
end
