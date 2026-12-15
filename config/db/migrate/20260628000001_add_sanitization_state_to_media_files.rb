# frozen_string_literal: true

ROM::SQL.migration do
  up do
    alter_table(:media_files) do
      add_column :scanning_started_at, DateTime, null: true
      add_column :sanitize_attempts,   Integer,  null: false, default: 0
      add_column :available_at,        DateTime, null: true, default: Sequel::CURRENT_TIMESTAMP
      add_column :locked_by,           String,   null: true
      add_column :locked_at,           DateTime, null: true
    end

    # Composite index for the relay's claim query:
    # WHERE (status = 'quarantined' OR status = 'scanning') AND available_at <= now()
    add_index :media_files, %i[status available_at],
              name: :index_media_files_status_available_at
  end

  down do
    drop_index :media_files, %i[status available_at],
               name: :index_media_files_status_available_at

    alter_table(:media_files) do
      drop_column :locked_at
      drop_column :locked_by
      drop_column :available_at
      drop_column :sanitize_attempts
      drop_column :scanning_started_at
    end
  end
end
