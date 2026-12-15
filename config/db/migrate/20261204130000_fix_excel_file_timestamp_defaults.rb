# frozen_string_literal: true

ROM::SQL.migration do
  up do
    alter_table :excel_files do
      set_column_default :created_at, Sequel::CURRENT_TIMESTAMP
      set_column_default :updated_at, Sequel::CURRENT_TIMESTAMP
    end
  end

  # Preserve valid defaults if this migration is rolled back: the previous
  # fixed timestamp depended on when that database was originally created.
  down {}
end
