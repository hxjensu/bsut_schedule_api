# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :event_teachers do 
      primary_key :id 

      foreign_key :event_id, :schedule_events, null: false, on_delete: :cascade
      foreign_key :teacher_on_kafedra_id, :teacher_on_kafedras, null: false, on_delete: :cascade
    end
  end
end
