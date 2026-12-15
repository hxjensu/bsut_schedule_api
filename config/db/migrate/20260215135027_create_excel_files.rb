# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :excel_files do 
      primary_key :id
      column :title, String, null: false
      column :storage_id, String, null: false
      column :status, String, null: false, default: "uploaded"
      column :metadata, :jsonb
      column :created_at, DateTime, null: false, default: "now()"
      column :updated_at, DateTime, null: false, default: "now()"
    end
  end
end
