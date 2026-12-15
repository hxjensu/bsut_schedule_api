# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :teacher_time_constraints do 
      primary_key :id 
      foreign_key :teacher_id, :teachers, null: false, on_delete: :cascade
      foreign_key :time_slot_id, :time_slots, null: false, on_delete: :cascade
      foreign_key :week_type_id, :week_types, null: false, on_delete: :cascade

      column :day_of_week, Integer, null: false
      column :is_available, TrueClass, default: false

      index [:teacher_id, :day_of_week]
    end
  end
end
