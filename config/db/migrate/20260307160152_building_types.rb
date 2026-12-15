# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :building_types do
      primary_key :id
      column :name, String, null: false, size: 30
      column :short_name, String, null: false, size: 30
    end
  end
end
