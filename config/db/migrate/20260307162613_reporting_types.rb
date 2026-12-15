# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    create_table :reporting_types do 
      primary_key :id
      foreign_key :report_type_id, :report_types, null: false, on_delete: :cascade

      column :hours, Integer
    end
  end
end
