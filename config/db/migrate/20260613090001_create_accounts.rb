# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :accounts do
      column :id, :uuid, primary_key: true, default: Sequel.function(:gen_random_uuid)
      column :email, String, null: false
      column :password_digest, String, null: false
      column :role, String, null: false
      column :status, String, null: false, default: "active"
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP
      column :updated_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      index Sequel.function(:lower, :email), name: :accounts_email_unique_idx, unique: true

      constraint(:accounts_role_check) do
        role =~ %w[super_admin faculty_admin kafedra_admin scheduler]
      end
      constraint(:accounts_status_check) do
        status =~ %w[active disabled]
      end
    end
  end
end
