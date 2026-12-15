# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :excel_files do
      add_foreign_key :uploaded_by_account_id, :accounts, type: :uuid, null: true, on_delete: :cascade
      add_index :uploaded_by_account_id
    end
  end
end
