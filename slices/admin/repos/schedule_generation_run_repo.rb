# frozen_string_literal: true

require "json"
require "digest"

module Admin
  module Repos
    class ScheduleGenerationRunRepo < Admin::DB::Repo
      commands :create

      LEASE_SECONDS = ENV.fetch("SCHEDULE_GENERATION_LEASE_SECONDS", "120").to_i

      raise ArgumentError, "SCHEDULE_GENERATION_LEASE_SECONDS must be positive" unless LEASE_SECONDS.positive?

      def enqueue(scope_type:, faculty_id:, semester_id:, requested_by_account_id:)
        create(
          scope_type:,
          faculty_id:,
          semester_id:,
          requested_by_account_id:,
          snapshot: {},
          source_digest: Digest::SHA256.hexdigest("{}"),
          status: "queued",
          phase: "queued",
          progress: { "phase" => "queued", "placed" => 0, "total" => 0 },
          event_sequence: 1
        )
      end

      def fetch(id)
        schedule_generation_runs.by_pk(id).one
      end

      def fetch_for_requester(id, requested_by_account_id:)
        schedule_generation_runs.where(id:, requested_by_account_id:).one
      end

      def fetch_progress(id, requested_by_account_id:)
        schedule_generation_runs.dataset.where(id:, requested_by_account_id:)
          .select(:status, :phase, :progress, :event_sequence).first
      end

      def cancel(id:, requested_by_account_id:)
        now = Time.now
        schedule_generation_runs.where(id:, requested_by_account_id:, status: %w[queued processing]).update(
          status: "cancelled", phase: "cancelled", snapshot: Sequel.lit("'{}'::jsonb"), proposal: nil,
          findings: Sequel.lit("'[]'::jsonb"), error_code: nil, completed_at: now,
          locked_by: nil, locked_at: nil, progress_token_digest: nil,
          progress: Sequel.lit("COALESCE(progress, '{}'::jsonb) || '{\"phase\":\"cancelled\"}'::jsonb"),
          revision: Sequel[:revision] + 1, event_sequence: Sequel[:event_sequence] + 1, updated_at: now
        ).positive?
      end

      def lock_for_update(id, requested_by_account_id: nil)
        scope = schedule_generation_runs.dataset.where(id:)
        scope = scope.where(requested_by_account_id:) if requested_by_account_id
        locked = scope.for_update.first
        locked && fetch(id)
      end

      def advance_publication(
        id:, requested_by_account_id: nil, expected_revision:, remaining_proposal:, snapshot:, source_digest:, findings:,
        published_count:
      )
        now = Time.now
        complete = remaining_proposal.empty?
        progress = { "phase" => (complete ? "published" : "proposed"),
                     "published_count" => published_count.to_i,
                     "remaining" => remaining_proposal.length }
        scope = schedule_generation_runs.where(id:, status: "proposed", revision: expected_revision.to_i)
        scope = scope.where(requested_by_account_id:) if requested_by_account_id
        scope.update(
          status: (complete ? "published" : "proposed"), phase: (complete ? "published" : "proposed"),
          published_at: (complete ? now : nil), proposal: Sequel.lit("?::jsonb", JSON.generate(remaining_proposal)),
          # Published runs no longer need their source snapshot. It can contain
          # teacher wishes and schedule details, so retain it only while an
          # unpublished proposal still depends on it.
          snapshot: (complete ? Sequel.lit("'{}'::jsonb") : Sequel.lit("?::jsonb", JSON.generate(snapshot))),
          source_digest:,
          findings: Sequel.lit("?::jsonb", JSON.generate(findings)),
          revision: Sequel[:revision] + 1, event_sequence: Sequel[:event_sequence] + 1,
          progress: Sequel.lit("?::jsonb", JSON.generate(progress)), updated_at: now
        ).positive?
      end

      def update_proposal(id:, requested_by_account_id:, expected_revision:, proposal:, findings:)
        schedule_generation_runs.where(
          id:, requested_by_account_id:, status: "proposed", revision: expected_revision.to_i
        ).update(
          proposal: Sequel.lit("?::jsonb", JSON.generate(proposal)),
          findings: Sequel.lit("?::jsonb", JSON.generate(findings)),
          revision: Sequel[:revision] + 1, event_sequence: Sequel[:event_sequence] + 1,
          updated_at: Time.now
        ).positive?
      end

      def fetch_pending(limit: 10)
        bounded = Integer(limit)
        raise ArgumentError, "limit must be between 1 and 100" unless (1..100).cover?(bounded)

        expired = Time.now - LEASE_SECONDS
        schedule_generation_runs.where {
          ((status =~ "queued") & (available_at <= Time.now)) |
            ((status =~ "processing") & (locked_at < expired))
        }.order(:available_at, :created_at).limit(bounded).select(:id).to_a
      end

      def claim(id, worker_id:, progress_token_digest:)
        transaction do
          expired = Time.now - LEASE_SECONDS
          rows = schedule_generation_runs.where(id:)
            .where {
              ((status =~ "queued") & (available_at <= Time.now)) |
                ((status =~ "processing") & (locked_at < expired))
            }
            .lock(skip_locked: true).to_a
          next nil if rows.empty?

          now = Time.now
          prior_progress = rows.first[:progress]
          busy_retries = prior_progress.is_a?(Hash) ? prior_progress.fetch("busy_retries", 0).to_i : 0
          progress = { "phase" => "preparing", "placed" => 0, "total" => 0 }
          progress["busy_retries"] = busy_retries if busy_retries.positive?
          schedule_generation_runs.where(id:).update(
            status: "processing", phase: "preparing", locked_by: worker_id,
            progress_token_digest:, locked_at: now,
            attempts: Sequel[:attempts] + 1, updated_at: now,
            event_sequence: Sequel[:event_sequence] + 1,
            progress: Sequel.lit("?::jsonb", JSON.generate(progress))
          )
          fetch(id)
        end
      end

      def store_snapshot(id:, worker_id:, snapshot:, source_digest:)
        schedule_generation_runs.where(id:, status: "processing", phase: "preparing", locked_by: worker_id).update(
          snapshot: Sequel.lit("?::jsonb", JSON.generate(snapshot)), source_digest:, updated_at: Time.now
        ).positive?
      end

      def reject_preparation(id:, worker_id:, error_code:)
        now = Time.now
        schedule_generation_runs.where(id:, status: "processing", phase: "preparing", locked_by: worker_id).update(
          status: "failed", phase: "failed", snapshot: Sequel.lit("'{}'::jsonb"),
          error_code: error_code.to_s, completed_at: now, locked_by: nil, locked_at: nil,
          progress_token_digest: nil, progress: Sequel.lit("'{\"phase\":\"failed\"}'::jsonb"),
          revision: Sequel[:revision] + 1, event_sequence: Sequel[:event_sequence] + 1, updated_at: now
        ).positive?
      end

      def checkpoint(id, worker_id:, phase:, placed:, total:, details: {})
        now = Time.now
        progress = { "phase" => phase.to_s, "placed" => placed.to_i, "total" => total.to_i }
          .merge(details.transform_keys(&:to_s))
        schedule_generation_runs.where(id:, status: "processing", locked_by: worker_id).update(
          phase:, locked_at: now, updated_at: now,
          event_sequence: Sequel[:event_sequence] + 1,
          progress: Sequel.lit("?::jsonb", JSON.generate(progress))
        ).positive?
      end

      def record_solver_progress(id, progress_token_digest:, metrics:)
        now = Time.now
        progress = { "phase" => "solving" }.merge(metrics.transform_keys(&:to_s))
        schedule_generation_runs.where(id:, status: "processing", phase: "solving", progress_token_digest:).update(
          progress: Sequel.lit("COALESCE(progress, '{}'::jsonb) || ?::jsonb", JSON.generate(progress)),
          updated_at: now, event_sequence: Sequel[:event_sequence] + 1
        ).positive?
      end

      def refresh_lease(id:, worker_id:, progress_token_digest:)
        schedule_generation_runs.where(id:, status: "processing", locked_by: worker_id,
                                       progress_token_digest:).update(locked_at: Time.now).positive?
      end

      def defer_solver_busy(id, worker_id:, retry_after_seconds:, busy_retries:)
        delay = Integer(retry_after_seconds)
        raise ArgumentError, "retry delay must be between 1 and 60 seconds" unless (1..60).cover?(delay)
        retries = Integer(busy_retries)
        raise ArgumentError, "busy retry count must be positive" unless retries.positive?

        now = Time.now
        progress = { "phase" => "queued", "retry_after_seconds" => delay, "busy_retries" => retries }
        schedule_generation_runs.where(id:, status: "processing", locked_by: worker_id).update(
          status: "queued", phase: "queued", available_at: now + delay,
          completed_at: nil, locked_by: nil, locked_at: nil, progress_token_digest: nil, error_code: nil,
          attempts: Sequel[:attempts] - 1,
          progress: Sequel.lit("COALESCE(progress, '{}'::jsonb) || ?::jsonb", JSON.generate(progress)),
          event_sequence: Sequel[:event_sequence] + 1, updated_at: now
        ).positive?
      end

      def complete(id, worker_id:, result:)
        placements = Array(result[:placements] || result["placements"])
        findings = Array(result[:findings] || result["findings"])
        solver_status = (result[:status] || result["status"]).to_s
        feasible = %w[optimal feasible].include?(solver_status)
        status = if feasible
          "proposed"
        elsif solver_status == "infeasible"
          "infeasible"
        else
          "failed"
        end
        error_code = status == "failed" ? (result[:reason] || result["reason"] || "NO_FEASIBLE_SOLUTION_WITHIN_BUDGET").to_s : nil
        solver_progress = (result[:solver_progress] || result["solver_progress"] || {}).transform_keys(&:to_s)
        transaction do
          attributes = {
            status:, phase: status,
            proposal: feasible ? Sequel.lit("?::jsonb", JSON.generate(placements)) : nil,
            findings: Sequel.lit("?::jsonb", JSON.generate(findings)),
            completed_at: Time.now, locked_by: nil, locked_at: nil, progress_token_digest: nil, error_code:,
            revision: Sequel[:revision] + 1, event_sequence: Sequel[:event_sequence] + 1,
            progress: Sequel.lit("?::jsonb", JSON.generate({ "phase" => status, "placed" => placements.length,
                                                            "total" => placements.length }.merge(solver_progress))),
            updated_at: Time.now
          }
          attributes[:snapshot] = Sequel.lit("'{}'::jsonb") unless feasible
          changed = schedule_generation_runs.where(id:, status: "processing", locked_by: worker_id).update(attributes)
          changed.positive?
        end
      end

      def fail(id, worker_id:, error_code:)
        transaction do
          row = schedule_generation_runs.where(id:, status: "processing", locked_by: worker_id).lock.to_a.first
          next false unless row

          terminal = row[:attempts].to_i >= 5
          phase = terminal ? "failed" : "retrying"
          attributes = {
            status: terminal ? "failed" : "queued", phase:, error_code: error_code.to_s,
            available_at: terminal ? row[:available_at] : Time.now + [2**row[:attempts].to_i, 300].min,
            completed_at: terminal ? Time.now : nil, locked_by: nil, locked_at: nil, progress_token_digest: nil,
            event_sequence: Sequel[:event_sequence] + 1,
            progress: Sequel.lit("jsonb_build_object('phase', ?)", phase), updated_at: Time.now
          }
          attributes[:snapshot] = Sequel.lit("'{}'::jsonb") if terminal
          schedule_generation_runs.where(id:).update(attributes)
          true
        end
      end
    end
  end
end
