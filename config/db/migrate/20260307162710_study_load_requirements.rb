# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :study_load_requirements do 
      primary_key :id
      foreign_key :stream_id, :curriculum_streams, null: false, on_delete: :cascade
      foreign_key :activity_type_id, :activity_types, null: false, on_delete: :cascade
      foreign_key :reporting_type_id, :reporting_types, null: false, on_delete: :cascade
      
      column :total_hours, Integer
      column :hours_per_event, Integer, default: 2
      column :requires_consecutive_pairs, TrueClass, default: false
      column :split_stategy, String, size: 10
    end
  end
end
