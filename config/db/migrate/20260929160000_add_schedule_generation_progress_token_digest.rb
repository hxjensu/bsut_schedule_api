# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :schedule_generation_runs do
      add_column :progress_token_digest, String, size: 64, null: true
    end
  end
end
