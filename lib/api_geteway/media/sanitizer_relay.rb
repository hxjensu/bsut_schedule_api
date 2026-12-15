# frozen_string_literal: true

require "logger"

module APIGeteway
  module Media
    # Durable background relay for media-file sanitization.
    #
    # Mirrors the outbox relay pattern (lib/api_geteway/outbox/relay.rb):
    # polls the database for unclaimed / stale-scanning records, dispatches
    # each through SanitizeMediaFile under a bounded concurrency limit, and
    # logs outcomes.
    #
    # ## Durability guarantee
    #
    # The relay is the source of truth for processing.  The BackgroundDispatcher
    # nudge in UploadMedia is a best-effort low-latency hint; if the nudge
    # thread dies before the pipeline completes, the relay recovers the file on
    # its next sweep via the stale-scanning reclaim path (scanning_started_at
    # older than MEDIA_SANITIZER_SCAN_TIMEOUT).
    #
    # ## Concurrency
    #
    # Candidates are processed in slices of MEDIA_SANITIZER_CONCURRENCY threads.
    # Each slice is fully joined before the next slice starts, bounding peak
    # thread count to the configured value without needing a thread pool library.
    #
    # ## Deployment
    #
    # Run as a separate container service (`bin/media_sanitizer`).  The service
    # is safe to run as a single instance; FOR UPDATE SKIP LOCKED inside
    # claim_single ensures idempotent claiming if multiple instances are deployed.
    class SanitizerRelay
      POLL_INTERVAL = ENV.fetch("MEDIA_SANITIZER_POLL_INTERVAL", "5").to_i
      BATCH_SIZE    = ENV.fetch("MEDIA_SANITIZER_BATCH_SIZE", "10").to_i
      CONCURRENCY   = ENV.fetch("MEDIA_SANITIZER_CONCURRENCY", "3").to_i
      SCAN_TIMEOUT  = ENV.fetch("MEDIA_SANITIZER_SCAN_TIMEOUT", "300").to_i

      def initialize(media_file_repo:, sanitize:, logger: nil)
        validate_settings!
        @repo      = media_file_repo
        @sanitize  = sanitize
        @logger    = logger || Logger.new($stdout)
        @worker_id = "media_sanitizer-#{Process.pid}"
      end

      # Blocking run loop.  Interrupted by SIGINT/SIGTERM (trap in bin/media_sanitizer).
      def run
        @logger.info "[media_sanitizer] started worker=#{@worker_id} " \
                     "concurrency=#{CONCURRENCY} poll=#{POLL_INTERVAL}s"
        loop do
          process_batch
          # A completed poll (including an empty queue) proves the loop is advancing.
          File.write(ENV.fetch("WORKER_HEARTBEAT_PATH", "/tmp/milk-worker-heartbeat"), Time.now.to_i.to_s)
          sleep POLL_INTERVAL
        end
      rescue Interrupt, SignalException
        @logger.info "[media_sanitizer] shutting down worker=#{@worker_id}"
      end

      # One-shot drain — processes all pending records without sleeping.
      # Useful for integration tests and one-off rake tasks.
      def drain
        loop do
          count = process_batch
          break if count.zero?
        end
      end

      private

      def validate_settings!
        raise ArgumentError, "MEDIA_SANITIZER_POLL_INTERVAL must be positive" unless POLL_INTERVAL.positive?
        raise ArgumentError, "MEDIA_SANITIZER_BATCH_SIZE must be between 1 and 1000" unless (1..1_000).cover?(BATCH_SIZE)
        raise ArgumentError, "MEDIA_SANITIZER_CONCURRENCY must be between 1 and 32" unless (1..32).cover?(CONCURRENCY)
        raise ArgumentError, "MEDIA_SANITIZER_SCAN_TIMEOUT must be positive" unless SCAN_TIMEOUT.positive?
      end

      def process_batch
        candidates = @repo.fetch_pending(
          limit:            BATCH_SIZE,
          scanning_timeout: SCAN_TIMEOUT
        )
        MilkDiscovery.heartbeat! if ENV["DISCOVERY_ENABLED"] == "1"
        return 0 if candidates.empty?

        @logger.info "[media_sanitizer] batch size=#{candidates.size} " \
                     "ids=#{candidates.map(&:id).join(',')}"

        # Process in slices of CONCURRENCY to bound peak thread count.
        candidates.each_slice(CONCURRENCY) do |slice|
          slice.map do |record|
            Thread.new do
              result = @sanitize.call(record.id)
              log_result(record.id, result)
            rescue StandardError => e
              # Unexpected exception escaping the service (SanitizeMediaFile
              # rescues all StandardError internally — this is a safety net).
              @logger.error "[media_sanitizer] id=#{record.id} unhandled " \
                            "exception_class=#{e.class.name}"
            end
          end.each(&:join)
        end

        candidates.size
      rescue StandardError => e
        @logger.error "[media_sanitizer] batch failed exception_class=#{e.class.name}"
        0
      end

      # Inspect a Dry::Monads Result using duck typing (success?/failure/value!)
      # rather than pattern matching on Success/Failure constants, since those
      # constants are not in scope outside of a Dry::Monads inclusion context.
      def log_result(id, result)
        if result.success?
          case result.value!
          when :skipped
            @logger.debug "[media_sanitizer] id=#{id} skipped (claimed by another worker)"
          else
            @logger.info "[media_sanitizer] id=#{id} clean"
          end
        else
          tag, reason = Array(result.failure)
          case tag
          when :retrying
            @logger.warn  "[media_sanitizer] id=#{id} retrying: #{reason}"
          when :rejected
            @logger.warn  "[media_sanitizer] id=#{id} rejected: #{reason}"
          when :system_error
            @logger.error "[media_sanitizer] id=#{id} system_error: #{reason}"
          else
            @logger.debug "[media_sanitizer] id=#{id} failure_tag=#{Array(result.failure).first}"
          end
        end
      end
    end
  end
end
