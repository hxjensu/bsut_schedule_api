# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :excel_files do
      add_column :original_filename, String, null: false, default: ""
    end
  end
end
