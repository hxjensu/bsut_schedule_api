# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :curriculum_streams do 
      primary_key :id
      foreign_key :group_id, :student_groups, null: false, on_delete: :cascade
      foreign_key :subject_id, :subjects, null: false, on_delete: :cascade
      foreign_key :kafedra_id, :kafedras, null: false, on_delete: :cascade
      
      column :semester, Integer
    end
  end
end
