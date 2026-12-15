# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :teachers do 
      primary_key :id
      foreign_key :post_id, :posts, null: false, on_delete: :cascade
      foreign_key :kafedra_id, :kafedras, null: false, on_delete: :cascade
      foreign_key :academic_degree_id, :academic_degrees, null: false, on_delete: :cascade
      foreign_key :academic_title_id, :academic_titles, null: false, on_delete: :cascade

      column :first_name, String, size: 50, null: false
      column :middle_name, String, size: 50, null: false
      column :last_name, String, size: 50, null: false

      column :sovmestitel, Integer
    end
  end
end
