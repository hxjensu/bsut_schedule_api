# frozen_string_literal: true

module Admin
  module Repos
    # Persistent queue and output catalogue for printable notices. The queue is
    # intentionally database-backed: the in-process dispatcher only nudges work;
    # the standalone relay reclaims interrupted or saturated jobs.
    class NoticeExportJobRepo < Admin::DB::Repo
      commands :create

      LEASE_SECONDS = ENV.fetch("NOTICE_EXPORT_LEASE_SECONDS", "600").to_i
      MAX_ATTEMPTS = ENV.fetch("NOTICE_EXPORT_MAX_ATTEMPTS", "5").to_i

      raise ArgumentError, "NOTICE_EXPORT_LEASE_SECONDS must be positive" unless LEASE_SECONDS.positive?
      raise ArgumentError, "NOTICE_EXPORT_MAX_ATTEMPTS must be between 1 and 20" unless (1..20).cover?(MAX_ATTEMPTS)

      def enqueue(kind:, teacher_id: nil, kafedra_id: nil, semester_id:, period_kind:, teacher_ids:, requested_by_account_id:)
        create(
          kind:                    kind,
          teacher_id:              teacher_id,
          kafedra_id:              kafedra_id,
          semester_id:             semester_id,
          period_kind:             period_kind,
          teacher_ids:             Array(teacher_ids).map(&:to_i).select(&:positive?).uniq,
          requested_by_account_id: requested_by_account_id,
          status:                  "queued",
          available_at:            Time.now
        )
      end

      def fetch(id)
        notice_export_jobs.by_pk(id).one
      end

      def files_for(job_id)
        notice_export_files.where(job_id: job_id).order(:id).to_a
      end

      def fetch_pending(limit:)
        bounded_limit = Integer(limit)
        raise ArgumentError, "limit must be between 1 and 1000" unless (1..1_000).cover?(bounded_limit)

        expired = Time.now - LEASE_SECONDS
        notice_export_jobs
          .where {
            ((status =~ "queued") & (available_at <= Time.now)) |
              ((status =~ "processing") & (locked_at < expired))
          }
          .order(:available_at, :created_at)
          .limit(bounded_limit)
          .to_a
      end

      # Atomically claims a queued job, or a stale processing job whose worker
      # stopped. SKIP LOCKED permits multiple relay processes without duplicate PDFs.
      def claim(id, worker_id:)
        transaction do
          expired = Time.now - LEASE_SECONDS
          rows = notice_export_jobs
            .where(id: id)
            .where {
              ((status =~ "queued") & (available_at <= Time.now)) |
                ((status =~ "processing") & (locked_at < expired))
            }
            .lock(skip_locked: true)
            .to_a
          next nil if rows.empty?

          now = Time.now
          notice_export_jobs.where(id: id).update(
            status: "processing", processing_started_at: now, locked_at: now,
            locked_by: worker_id, attempts: Sequel[:attempts] + 1, updated_at: now
          )
          fetch(id)
        end
      end

      def complete(id, worker_id:, storage_id:, files:)
        transaction do
          changed = notice_export_jobs.where(id: id, status: "processing", locked_by: worker_id).update(
            status: "done", storage_id: storage_id, completed_at: Time.now,
            locked_at: nil, locked_by: nil, last_error: nil, updated_at: Time.now
          )
          next false if changed.zero?

          Array(files).each do |file|
            notice_export_files.command(:create).call(
              job_id: id, teacher_id: file.fetch(:teacher_id, nil), role: file.fetch(:role),
              storage_id: file.fetch(:storage_id), filename: file.fetch(:filename)
            )
          end
          true
        end
      end

      # A batch may take longer than its lease. Do not let an abandoned worker
      # renew a job that another relay has already reclaimed.
      def renew_lease(id, worker_id:)
        now = Time.now
        notice_export_jobs.where(id: id, status: "processing", locked_by: worker_id).update(
          locked_at: now, updated_at: now
        ).positive?
      end

      # Keep diagnostic details server-side. The polling response intentionally has
      # only the stable user-safe error code, never exception text or object keys.
      def fail(id, worker_id:, error:)
        transaction do
          row = notice_export_jobs.where(id: id, status: "processing", locked_by: worker_id).lock.to_a.first
          next false unless row

          attempts = row[:attempts].to_i
          terminal = attempts >= MAX_ATTEMPTS
          notice_export_jobs.where(id: id).update(
            status: terminal ? "failed" : "queued",
            available_at: terminal ? row[:available_at] : Time.now + [2**attempts, 3600].min,
            locked_at: nil, locked_by: nil,
            last_error: error.to_s.slice(0, 120), updated_at: Time.now
          )
          true
        end
      end
    end
  end
end
