# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :event_outbox do
      primary_key :id, :uuid, default: Sequel.function(:gen_random_uuid)
      column :channel,      String,  null: false
      column :payload,      :jsonb,  null: false, default: Sequel.lit("'{}'::jsonb")
      column :status,       String,  null: false, default: "pending"
      column :attempts,     Integer, null: false, default: 0
      column :last_error,   String
      column :available_at, DateTime, null: false, default: Sequel.lit("now()")
      column :locked_at,    DateTime
      column :locked_by,    String
      column :created_at,   DateTime, null: false, default: Sequel.lit("now()")
      column :published_at, DateTime

      constraint :status_check, Sequel.lit("status IN ('pending', 'published', 'failed')")

      index [:status, :available_at]
    end
  end
end
