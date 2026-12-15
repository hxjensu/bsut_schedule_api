# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    alter_table :study_load_requirements do 
      drop_column :total_hours

      drop_foreign_key :reporting_type_id
    end
  end
end
