# frozen_string_literal: true

module Admin
  module Repos
    class MediaFileRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      # Maximum number of sanitization attempts before a record is
      # terminally rejected.  Configurable via env for emergency overrides.
      MAX_ATTEMPTS = ENV.fetch("MEDIA_SANITIZER_MAX_ATTEMPTS", "5").to_i

      raise ArgumentError, "MEDIA_SANITIZER_MAX_ATTEMPTS must be between 1 and 20" unless (1..20).cover?(MAX_ATTEMPTS)

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).order(Sequel.desc(:created_at)).to_a
      end

      def by_account(account_id, page:, per_page:)
        aggregate
          .where(uploaded_by_account_id: account_id)
          .page(page).per_page(per_page)
          .order(Sequel.desc(:created_at))
          .to_a
      end

      def pending_sanitization
        media_files.where(status: "quarantined").to_a
      end

      # ── Relay claim / scheduling ────────────────────────────────────────────

      # Returns a batch of records that are ready for (re-)processing:
      #   - status = 'quarantined' AND available_at <= now  (freshly uploaded)
      #   - status = 'scanning'   AND scanning_started_at < now - scanning_timeout
      #     (stale — the previous worker died or timed out)
      #
      # Does NOT lock rows.  The actual atomic claim happens inside the service
      # via claim_single, which uses FOR UPDATE SKIP LOCKED.  This method is
      # a scheduling hint for the relay loop — double-fetching is harmless.
      def fetch_pending(limit:, scanning_timeout: 300)
        batch_limit = Integer(limit)
        raise ArgumentError, "limit must be between 1 and 1000" unless (1..1_000).cover?(batch_limit)
        timeout = Integer(scanning_timeout)
        raise ArgumentError, "scanning_timeout must be positive" unless timeout.positive?

        threshold = Time.now - timeout

        media_files
          .where {
            ((status =~ "quarantined") & (available_at <= Time.now)) |
            ((status =~ "scanning") & (scanning_started_at < threshold) & (available_at <= Time.now))
          }
          .order(:available_at)
          .limit(batch_limit)
          .to_a
      end

      # Atomically claims a single media_file row for processing.
      #
      # Eligible rows:
      #   - status = 'quarantined' AND available_at <= now
      #   - status = 'scanning' AND scanning_started_at < now - scanning_timeout
      #     (stale lock reclaim)
      #
      # Uses FOR UPDATE SKIP LOCKED so concurrent callers never double-claim.
      # Returns the updated record, or nil if the row is not claimable (already
      # held by another worker, terminal, or not yet available).
      def claim_single(id, scanning_timeout: 300)
        timeout = Integer(scanning_timeout)
        raise ArgumentError, "scanning_timeout must be positive" unless timeout.positive?

        transaction do
          threshold = Time.now - timeout
          now       = Time.now

          rows = media_files
            .where(id: id)
            .where {
              ((status =~ "quarantined") & (available_at <= now)) |
              ((status =~ "scanning") & (scanning_started_at < threshold))
            }
            .lock(skip_locked: true)
            .to_a

          next nil if rows.empty?

          media_files.where(id: id).update(
            status:              "scanning",
            scanning_started_at: now,
            sanitize_attempts:   Sequel[:sanitize_attempts] + 1,
            locked_at:           now,
            updated_at:           now
          )

          fetch(id)
        end
      end

      # Reschedules a failed job with exponential backoff.
      # After MAX_ATTEMPTS the record is terminally rejected.
      def reschedule(id, error:)
        row = media_files.where(id: id).one
        return unless row

        attempts = row[:sanitize_attempts] || 0

        if attempts >= MAX_ATTEMPTS
          mark_rejected(id,
                        reason: "Exhausted #{MAX_ATTEMPTS} sanitization attempts. " \
                                "Last error: #{error.to_s.slice(0, 300)}")
          return
        end

        backoff = [2**attempts, 3600].min  # cap at 1 hour

        media_files.where(id: id).update(
          status:       "quarantined",  # re-enters the normal claim path
          available_at: Time.now + backoff,
          locked_by:    nil,
          locked_at:    nil,
          updated_at:   Time.now
        )
      end

      # ── Status transitions ──────────────────────────────────────────────────

      def mark_scanning(id)
        update(id, status: "scanning", updated_at: Time.now)
      end

      def mark_clean(id, clean_storage_id:)
        update(id,
               status:           "clean",
               clean_storage_id: clean_storage_id,
               locked_by:        nil,
               locked_at:        nil,
               updated_at:       Time.now)
      end

      def mark_rejected(id, reason:)
        update(id,
               status:           "rejected",
               rejection_reason: reason,
               locked_by:        nil,
               locked_at:        nil,
               updated_at:       Time.now)
      end

      private

      def aggregate
        media_files
      end
    end
  end
end
