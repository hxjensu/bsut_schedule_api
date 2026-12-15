# frozen_string_literal: true

# A membership row granting one account authority over a single faculty OR a single
# kafedra. An account may hold several scopes (e.g. one person administering two
# kafedras). super_admin / scheduler accounts carry no scope rows — their authority is
# global and is decided by role alone.
ROM::SQL.migration do
  change do
    create_table :account_scopes do
      primary_key :id
      foreign_key :account_id, :accounts, type: :uuid, null: false, on_delete: :cascade
      foreign_key :faculty_id, :faculties, null: true, on_delete: :cascade
      foreign_key :kafedra_id, :kafedras, null: true, on_delete: :cascade

      index %i[account_id faculty_id kafedra_id], unique: true, name: :account_scopes_unique_idx

      # Exactly one of (faculty_id, kafedra_id) must be present.
      constraint(
        :account_scopes_exactly_one_target,
        Sequel.lit("(faculty_id IS NOT NULL)::int + (kafedra_id IS NOT NULL)::int = 1")
      )
    end
  end
end
