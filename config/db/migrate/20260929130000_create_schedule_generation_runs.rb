# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :schedule_generation_runs do
      primary_key :id, :uuid, default: Sequel.function(:gen_random_uuid)

      column :scope_type, String, null: false
      foreign_key :faculty_id, :faculties, null: true, on_delete: :restrict
      foreign_key :semester_id, :semesters, null: false, on_delete: :restrict
      foreign_key :requested_by_account_id, :accounts, type: :uuid, null: false, on_delete: :restrict

      column :status, String, null: false, default: "queued"
      column :phase, String, null: false, default: "queued"
      column :progress, :jsonb, null: false, default: Sequel.lit("'{}'::jsonb")
      # Immutable input and private proposal are stored separately from published events.
      column :snapshot, :jsonb, null: false
      column :proposal, :jsonb, null: true
      column :findings, :jsonb, null: false, default: Sequel.lit("'[]'::jsonb")
      column :source_digest, String, size: 64, null: false
      column :revision, Integer, null: false, default: 0
      column :event_sequence, Integer, null: false, default: 0

      column :attempts, Integer, null: false, default: 0
      column :available_at, DateTime, null: false, default: Sequel.lit("now()")
      column :locked_by, String, null: true
      column :locked_at, DateTime, null: true
      column :error_code, String, null: true
      column :completed_at, DateTime, null: true
      column :created_at, DateTime, null: false, default: Sequel.lit("now()")
      column :updated_at, DateTime, null: false, default: Sequel.lit("now()")

      constraint :schedule_generation_scope_check,
                 Sequel.lit("(scope_type = 'faculty' AND faculty_id IS NOT NULL) OR " \
                            "(scope_type = 'university' AND faculty_id IS NULL)")
      constraint :schedule_generation_status_check,
                 Sequel.lit("status IN ('queued', 'processing', 'proposed', 'infeasible', 'failed', 'cancelled', 'published')")
      constraint :schedule_generation_revision_check, Sequel.lit("revision >= 0 AND event_sequence >= 0")

      index %i[status available_at locked_at], name: :schedule_generation_runs_claim_idx
      index %i[requested_by_account_id created_at], name: :schedule_generation_runs_owner_idx
      index %i[faculty_id semester_id status], name: :schedule_generation_runs_scope_idx
    end
  end
end
