# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :schedule_generation_runs do
      add_column :published_at, DateTime, null: true
    end
  end
end
