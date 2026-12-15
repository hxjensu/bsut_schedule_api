# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :event_transfers do
      add_column :cancelled_at_destination, TrueClass, null: false, default: false
      add_constraint(:event_transfers_cancelled_destination_check,
                     Sequel.lit("NOT cancelled_at_destination OR transfer_type = 'moved'"))
    end
  end
end
