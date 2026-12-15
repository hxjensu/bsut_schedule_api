# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :audit_logs do
      primary_key :id
      foreign_key :user_id, :accounts, type: :uuid, null: true, on_delete: :set_null

      column :action,      String, null: false
      column :entity_type, String, null: false
      column :entity_id,   Integer
      column :before_data, :jsonb
      column :after_data,  :jsonb
      column :ip_address,  :inet
      column :created_at,  DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      index %i[entity_type entity_id]
      index :created_at
    end
  end
end
