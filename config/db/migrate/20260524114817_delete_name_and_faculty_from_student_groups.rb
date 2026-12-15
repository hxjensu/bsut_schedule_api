# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    alter_table :student_groups do
      drop_column :name
      drop_foreign_key :faculty_id
    end
  end
end
