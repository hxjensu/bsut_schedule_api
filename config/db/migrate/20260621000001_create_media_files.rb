ROM::SQL.migration do
  up do
    create_table(:media_files) do
      primary_key :id

      column :title,              String,  null: false
      column :storage_id,         String               # quarantine bucket object key
      column :clean_storage_id,   String               # clean bucket object key (set after sanitization)
      column :original_mime,      String               # client-declared Content-Type
      column :detected_mime,      String               # magic-byte detected MIME (authoritative)
      column :file_size,          Integer
      column :status,             String,  null: false, default: "quarantined"
      # quarantined → scanning → clean | rejected
      column :rejection_reason,   String
      column :metadata,           :jsonb

      foreign_key :uploaded_by_account_id, :accounts, type: :uuid, null: true, on_delete: :cascade

      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP
      column :updated_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP
    end

    add_index :media_files, :status
    add_index :media_files, :uploaded_by_account_id
  end

  down do
    drop_table(:media_files)
  end
end
