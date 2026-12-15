# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    alter_table :teaching_assignments do 
      add_foreign_key :teacher_on_kafedra_id, :teacher_on_kafedras, null: false, on_delete: :cascade
    end
  end
end
