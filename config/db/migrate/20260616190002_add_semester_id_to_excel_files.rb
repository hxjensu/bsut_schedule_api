# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :excel_files do
      add_foreign_key :semester_id, :semesters, null: true, on_delete: :set_null
    end
  end
end
