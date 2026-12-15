# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :event_consumptions do
      primary_key :id, :uuid, default: Sequel.function(:gen_random_uuid)
      column :consumer,     String,   null: false
      column :event_id,     String,   null: false
      column :processed_at, DateTime, null: false, default: Sequel.lit("now()")

      unique %i[consumer event_id], name: :event_consumptions_consumer_event_uidx
      index :processed_at
    end
  end
end
