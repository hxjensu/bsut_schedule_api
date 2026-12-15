# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :teacher_on_kafedras do 
      primary_key :id 
      foreign_key :teacher_id, :teachers, null: false, on_delete: :cascade
      foreign_key :kafedra_id, :kafedras, null: false, on_delete: :cascade

      column :pochasovoy, Integer, default: 0

      index [:teacher_id, :kafedra_id]
    end
  end
end
