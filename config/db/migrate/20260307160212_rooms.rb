# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :rooms do 
      primary_key :id 
      foreign_key :building_id, :buildings, null: false, on_delete: :cascade
      foreign_key :room_type_id, :room_types, null: false, on_delete: :cascade

      column :name, String, size: 30
      column :number, String, size: 20

    end
  end
end
