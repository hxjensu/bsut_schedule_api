# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :room_avialabilities do
      primary_key :id, null: false
      foreign_key :room_id, :rooms, on_delete: :cascade, null: false
      foreign_key :aviability_type_id, :aviability_types, on_delete: :cascade, null: false

      column :name, String, size: 30, null: false
      column :number, Integer
    end
  end
end
