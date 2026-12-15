# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    alter_table :student_groups do
      add_foreign_key :speciality_id, :specialities, null: false, on_delete: :cascade
    end
  end
end
