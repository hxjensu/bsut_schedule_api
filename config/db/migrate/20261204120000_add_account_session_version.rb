# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :accounts do
      add_column :session_version, :bigint, null: false, default: 1
      add_constraint(:accounts_session_version_positive, Sequel.lit('session_version > 0'))
    end
  end
end
