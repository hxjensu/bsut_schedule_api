# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :assignment_room_references do 
      primary_key :id 

      foreign_key :teaching_assignment_id, :teaching_assignments, null: false, on_delete: :cascade
      foreign_key :room_id, :rooms, null: false, on_delete: :cascade

      column :priority_level, Integer, default: 3, null: false

      index [:teaching_assignment_id, :room_id], unique: true
    end
  end
end
