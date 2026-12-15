# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    alter_table :curriculum_streams do 
      drop_foreign_key :group_id
      add_foreign_key :group_semester_id, :student_group_semesters, null: false, on_delete: :cascade
    end
  end
end
