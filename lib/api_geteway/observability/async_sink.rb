# frozen_string_literal: true

require "thread"
require "logger"
require "json"
require "fileutils"

module APIGeteway
  module Observability
    # Thread-safe bounded queue that serialises log events to a file asynchronously.
    #
    # Fiber-scheduler note (Phase 5 audit):
    #   The writer thread uses a blocking `SizedQueue#pop` — this does NOT yield
    #   to the Async reactor, which is correct: the writer must never block a
    #   Puma or Falcon request fiber.  Under Falcon, this dedicated thread is
    #   kept as-is.  The `SizedQueue` interaction is fiber-safe because Ruby
    #   SizedQueue uses native mutexes that the fiber scheduler does not need
    #   to be aware of for correctness (only for throughput).
    # The request thread does one SizedQueue#push (non-blocking, drops on full).
    # A single dedicated writer thread dequeues and writes JSON lines.
    class AsyncSink
      SENTINEL = :__stop__

      attr_reader :dropped

      # Minimum interval between "events dropped" warnings, so a sustained
      # overload logs periodically instead of once per dropped event.
      REPORT_INTERVAL_SECS = 30

      def initialize(path:, queue_size: 4096, whois_resolver: nil)
        @queue           = SizedQueue.new(queue_size)
        @dropped         = 0
        @reported_dropped = 0
        @last_report_at  = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        @whois_resolver  = whois_resolver
        @file            = open_log_file(path)
        @thread          = start_writer_thread
      end

      # Called from the request thread — must never block.
      def push(event)
        @queue.push(event, true)  # non_block: true → raises ThreadError if full
      rescue ThreadError
        @dropped += 1
      end

      def shutdown
        @queue.push(SENTINEL)
        @thread.join(5)
      ensure
        @file.flush rescue nil
      end

      private

      def open_log_file(path)
        FileUtils.mkdir_p(File.dirname(path))
        File.open(path, "a").tap { |f| f.sync = true }
      end

      def start_writer_thread
        Thread.new do
          loop do
            event = @queue.pop
            break if event == SENTINEL

            enriched = enrich(event)
            @file.puts(JSON.generate(enriched))
            report_drops_if_due
          rescue StandardError => e
            # writer must never die — log to stderr and continue
            $stderr.puts "[access_logger] writer error: #{e.class}"
          end
        end.tap { |t| t.name = "access-log-writer" }
      end

      # Runs on the dedicated writer thread (never the request thread), so this
      # is free to log without risking backpressure on the request path — unlike
      # @dropped itself, which previously sat unread and gave no operational
      # visibility that events were being silently discarded under load.
      def report_drops_if_due
        return if @dropped == @reported_dropped

        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        return if now - @last_report_at < REPORT_INTERVAL_SECS

        $stderr.puts "[access_logger] #{@dropped - @reported_dropped} events dropped " \
                     "(#{@dropped} total) — queue full"
        @reported_dropped = @dropped
        @last_report_at   = now
      end

      def enrich(event)
        return event unless @whois_resolver && event[:ip]

        info = @whois_resolver.lookup(event[:ip])
        event.merge(whois: info)
      end
    end
  end
end
