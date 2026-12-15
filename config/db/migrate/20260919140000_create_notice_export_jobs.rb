# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :notice_export_jobs do
      primary_key :id, :uuid, default: Sequel.function(:gen_random_uuid)

      column :kind,        String, null: false # teacher | kafedra_batch
      column :status,      String, null: false, default: "queued"
      column :teacher_id,  Integer, null: true
      column :kafedra_id,  Integer, null: true
      column :semester_id, Integer, null: false
      column :period_kind, String, null: false
      # Batch membership is snapshotted when the request is accepted. A later
      # department-membership change cannot alter a queued export unexpectedly.
      column :teacher_ids, :jsonb, null: false, default: Sequel.lit("'[]'::jsonb")
      column :storage_id,  String, null: true # merged batch or single-teacher PDF

      foreign_key :requested_by_account_id, :accounts, type: :uuid, null: false, on_delete: :restrict

      column :attempts,          Integer,  null: false, default: 0
      column :available_at,      DateTime, null: false, default: Sequel.lit("now()")
      column :processing_started_at, DateTime, null: true
      column :locked_by,         String,   null: true
      column :locked_at,         DateTime, null: true
      column :last_error,        String,   null: true
      column :completed_at,      DateTime, null: true
      column :created_at,        DateTime, null: false, default: Sequel.lit("now()")
      column :updated_at,        DateTime, null: false, default: Sequel.lit("now()")

      constraint :notice_export_jobs_kind_check,
                 Sequel.lit("kind IN ('teacher', 'kafedra_batch')")
      constraint :notice_export_jobs_status_check,
                 Sequel.lit("status IN ('queued', 'processing', 'done', 'failed')")
      constraint :notice_export_jobs_period_check,
                 Sequel.lit("period_kind IN ('lecture_week', 'exam_session')")
      constraint :notice_export_jobs_source_check,
                 Sequel.lit("(kind = 'teacher' AND teacher_id IS NOT NULL AND kafedra_id IS NULL) OR " \
                            "(kind = 'kafedra_batch' AND kafedra_id IS NOT NULL AND teacher_id IS NULL)")

      index %i[status available_at locked_at], name: :notice_export_jobs_claim_idx
      index :requested_by_account_id
      index :teacher_id
      index :kafedra_id
    end

    create_table :notice_export_files do
      primary_key :id
      foreign_key :job_id, :notice_export_jobs, type: :uuid, null: false, on_delete: :cascade
      foreign_key :teacher_id, :teachers, null: true, on_delete: :restrict

      column :role,       String, null: false # merged | teacher
      column :storage_id, String, null: false
      column :filename,   String, null: false
      column :created_at, DateTime, null: false, default: Sequel.lit("now()")

      constraint :notice_export_files_role_check, Sequel.lit("role IN ('merged', 'teacher')")
      index %i[job_id role teacher_id], unique: true, name: :notice_export_files_unique_idx
    end
  end
end
