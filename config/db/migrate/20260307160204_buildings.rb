# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :buildings do
      primary_key :id
      foreign_key :building_type_id, :building_types, null: false, on_delete: :cascade

      column :number, Integer
    end
  end
end
