# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :aviability_types do
      primary_key :id, null: false

      column :name, String, size: 30, null: false
    end
  end
end
