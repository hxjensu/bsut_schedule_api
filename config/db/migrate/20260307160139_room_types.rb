# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :room_types do 
      primary_key :id
      foreign_key :activity_type_id, :activity_types, on_delete: :cascade, null: false

      column :name, String, size: 25, null: false
    end
  end
end
