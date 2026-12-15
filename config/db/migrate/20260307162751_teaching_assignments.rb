# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :teaching_assignments do 
      primary_key :id 

      foreign_key :load_requirement_id, :study_load_requirements, null: false, on_delete: :cascade
      foreign_key :teacher_id, :teachers, null: false, on_delete: :cascade

      column :hours_assigned, Integer
    end
  end
end
