# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :teacher_schedule_wishes do
      primary_key :id, :uuid, default: Sequel.function(:gen_random_uuid)
      foreign_key :teacher_id, :teachers, null: false, on_delete: :restrict
      foreign_key :semester_id, :semesters, null: false, on_delete: :restrict
      foreign_key :submitted_by_account_id, :accounts, type: :uuid, null: false, on_delete: :restrict
      foreign_key :reviewed_by_account_id, :accounts, type: :uuid, null: true, on_delete: :restrict

      column :source_text, String, size: 2000, null: false
      column :compiled_proposals, :jsonb, null: false, default: Sequel.lit("'[]'::jsonb")
      column :findings, :jsonb, null: false, default: Sequel.lit("'[]'::jsonb")
      column :compiler_version, String, size: 40, null: false
      column :status, String, size: 20, null: false, default: "submitted"
      column :revision, Integer, null: false, default: 0
      column :submitted_at, DateTime, null: false, default: Sequel.lit("now()")
      column :reviewed_at, DateTime, null: true
      column :created_at, DateTime, null: false, default: Sequel.lit("now()")
      column :updated_at, DateTime, null: false, default: Sequel.lit("now()")

      constraint :teacher_schedule_wishes_text_check, Sequel.lit("length(btrim(source_text)) BETWEEN 1 AND 2000")
      constraint :teacher_schedule_wishes_status_check,
                 Sequel.lit("status IN ('submitted', 'review', 'approved', 'rejected')")
      constraint :teacher_schedule_wishes_revision_check, Sequel.lit("revision >= 0")
      index %i[teacher_id semester_id submitted_at], name: :teacher_schedule_wishes_teacher_idx
      index %i[semester_id status submitted_at], name: :teacher_schedule_wishes_review_idx
    end
  end
end
