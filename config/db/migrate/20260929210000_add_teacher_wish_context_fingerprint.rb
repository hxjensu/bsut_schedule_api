# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :teacher_schedule_wishes do
      add_column :context_fingerprint, String, size: 64, null: true
    end
  end
end
