# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :schedule_events do 
      primary_key :id
      foreign_key :load_requirement_id, :study_load_requirements, null: false, on_delete: :cascade
      foreign_key :time_slot_id, :time_slots, null: false, on_delete: :cascade
      foreign_key :room_id, :rooms, null: false, on_delete: :cascade
      foreign_key :week_type_id, :week_types, null: false, on_delete: :cascade

      column :status, String, size: 25, null: false
      column :subgroup_number, Integer, null: false, default: 0
      column :is_manual_change, TrueClass, default: false
      column :change_reason, String
      column :error, String

      column :sovmestitel, Integer
    end
  end
end
