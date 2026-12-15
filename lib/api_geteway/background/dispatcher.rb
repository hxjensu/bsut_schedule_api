# frozen_string_literal: true

require "async"
require "concurrent"

module APIGeteway
  module Background
    # Phase-2: fiber-aware background dispatcher.
    #
    # Each dispatched job runs on a bounded pool of worker threads so the calling
    # Puma thread returns immediately (the HTTP response is never blocked), while
    # capping the number of OS threads a burst of requests can spawn — unlike a
    # raw `Thread.new` per dispatch, which has no ceiling. Inside a worker thread,
    # the job runs under an `Async` fiber reactor, which:
    #
    #   - Enables fiber-scheduler-aware I/O for any `async`-compatible libraries
    #     used inside the job (async-redis, async-http in Phase 5).
    #   - Allows internal concurrency via `Async::Barrier` / `task.async` within
    #     the same thread (e.g. running ClamAV + image processing concurrently).
    #   - Does NOT interfere with Puma's thread pool or the main GIL.
    #
    # Every dispatch here is a best-effort, low-latency nudge — the outbox/relay
    # mechanisms it fires alongside (SanitizerRelay, outbox relay) are the durable
    # backstop, so a job dropped under sustained overload is recovered on their
    # next sweep rather than lost. That's what makes discarding on saturation
    # (rather than blocking the caller or growing the queue unboundedly) safe here.
    #
    # Phase 5 swap: pair with async-aware connection pools (async-redis, async-pg)
    # to eliminate any remaining blocking I/O inside the reactor.
    class Dispatcher
      MAX_THREADS = ENV.fetch("BACKGROUND_DISPATCHER_MAX_THREADS", "10").to_i
      MAX_QUEUE   = ENV.fetch("BACKGROUND_DISPATCHER_MAX_QUEUE", "500").to_i

      def initialize(logger: nil)
        @logger = logger
        @pool = Concurrent::ThreadPoolExecutor.new(
          min_threads:     0,
          max_threads:     MAX_THREADS,
          max_queue:       MAX_QUEUE,
          fallback_policy: :discard
        )
      end

      def dispatch(callable = nil, &block)
        job = callable || block
        raise ArgumentError, "dispatch requires a callable or block" unless job

        posted = @pool.post do
          Async { job.call }
        rescue StandardError => e
          _log_job_failure(e)
        end

        _log_saturation unless posted
        posted
      end

      private

      def _log_job_failure(e)
        message = "[BackgroundDispatcher] job failed exception_class=#{e.class.name}"
        @logger ? @logger.warn(message) : warn(message)
      end

      def _log_saturation
        message = "[BackgroundDispatcher] pool saturated (max_threads=#{MAX_THREADS} " \
                  "max_queue=#{MAX_QUEUE}) — job discarded"
        @logger ? @logger.warn(message) : warn(message)
      end
    end
  end
end
