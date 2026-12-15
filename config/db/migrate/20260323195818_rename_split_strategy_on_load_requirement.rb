# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  change do
    alter_table :study_load_requirements do
      rename_column :split_stategy, :split_strategy
    end
  end
end
