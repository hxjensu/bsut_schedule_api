# frozen_string_literal: true

module Admin
  module Repos
    class EventOutboxRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      # Enqueue a new outbox entry (call inside a DB transaction alongside excel_files.create)
      def enqueue(channel:, payload:)
        event_outbox.command(:create).call(
          channel: channel,
          payload: payload,
          status: "pending",
          available_at: Time.now
        )
      end

      # Claim a batch of pending rows for publishing (FOR UPDATE SKIP LOCKED — safe for concurrent relays)
      LEASE_SECONDS = 60

      def claim_batch(limit: 10, worker_id: nil)
        owner = worker_id || "relay"
        now = Time.now
        transaction do
          rows = event_outbox
            .where(status: "pending")
            .where { available_at <= now }
            .where { (locked_at =~ nil) | (locked_at <= (now - LEASE_SECONDS)) }
            .order(:available_at)
            .limit(limit)
            .lock(skip_locked: true)
            .to_a
          next rows if rows.empty?

          ids = rows.map(&:id)
          event_outbox.where(id: ids).update(locked_at: now, locked_by: owner)
          rows.map { |row| row.to_h.merge(locked_at: now, locked_by: owner) }
        end
      end

      # Mark a row as successfully published
      def mark_published(id, worker_id: nil)
        scope = event_outbox.where(id: id)
        scope = scope.where(locked_by: worker_id) if worker_id
        scope.update(status: "published", published_at: Time.now, locked_at: nil, locked_by: nil)
      end

      # Mark a row as failed with exponential backoff on available_at
      def mark_failed(id, error:, worker_id: nil)
        scope = event_outbox.where(id: id)
        scope = scope.where(locked_by: worker_id) if worker_id
        row = scope.one
        return unless row
        attempts = (row[:attempts] || 0) + 1
        backoff_seconds = [2**attempts, 3600].min  # cap at 1 hour
        scope.update(
          status: attempts >= 5 ? "failed" : "pending",
          attempts: attempts,
          last_error: error.to_s.slice(0, 120),
          available_at: Time.now + backoff_seconds,
          locked_at: nil,
          locked_by: nil
        )
      end

      # Explicit operator recovery for terminal rows. Only rows already marked
      # failed can be requeued; pending and published rows are left untouched.
      # Callers must provide concrete IDs so a poison event cannot be replayed
      # accidentally as a bulk reset.
      def requeue_failed(ids:)
        stable_ids = Array(ids).map(&:to_s).map(&:strip).reject(&:empty?).uniq
        return 0 if stable_ids.empty?

        event_outbox
          .where(id: stable_ids, status: "failed")
          .update(
            status: "pending",
            attempts: 0,
            last_error: nil,
            available_at: Time.now,
            locked_at: nil,
            locked_by: nil,
            published_at: nil
          )
      end
    end
  end
end
