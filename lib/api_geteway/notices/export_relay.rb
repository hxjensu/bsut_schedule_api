# frozen_string_literal: true

require "logger"
require "securerandom"

module APIGeteway
  module Notices
    # Durable counterpart to the in-process dispatcher nudge. Repeated runs are
    # safe: the repository claims one row with FOR UPDATE SKIP LOCKED and reclaims
    # only leases abandoned by a dead worker.
    class ExportRelay
      POLL_INTERVAL = ENV.fetch("NOTICE_EXPORT_POLL_INTERVAL", "5").to_i
      BATCH_SIZE = ENV.fetch("NOTICE_EXPORT_BATCH_SIZE", "10").to_i

      def initialize(jobs:, generate:, logger: nil)
        raise ArgumentError, "NOTICE_EXPORT_POLL_INTERVAL must be positive" unless POLL_INTERVAL.positive?
        raise ArgumentError, "NOTICE_EXPORT_BATCH_SIZE must be between 1 and 1000" unless (1..1_000).cover?(BATCH_SIZE)

        @jobs = jobs
        @generate = generate
        @logger = logger || Logger.new($stdout)
        @worker_id = "notice_export-#{Process.pid}-#{SecureRandom.hex(6)}"
      end

      def run
        @logger.info "[notice_export] started worker=#{@worker_id}"
        loop do
          process_batch
          # A completed poll (including an empty queue) proves the loop is advancing.
          File.write(ENV.fetch("WORKER_HEARTBEAT_PATH", "/tmp/milk-worker-heartbeat"), Time.now.to_i.to_s)
          sleep POLL_INTERVAL
        end
      rescue Interrupt, SignalException
        @logger.info "[notice_export] shutting down worker=#{@worker_id}"
      end

      def drain
        loop do
          count = process_batch
          break if count.zero?
        end
      end

      private

      def process_batch
        candidates = @jobs.fetch_pending(limit: BATCH_SIZE)
        MilkDiscovery.heartbeat! if ENV["DISCOVERY_ENABLED"] == "1"
        candidates.each do |job|
          @generate.call(job_id: job.id, worker_id: @worker_id)
        rescue StandardError => e
          @logger.warn "[notice_export] id=#{job.id} failed exception_class=#{e.class.name}"
        end
        candidates.size
      rescue StandardError => e
        @logger.error "[notice_export] batch failed exception_class=#{e.class.name}"
        0
      end
    end
  end
end
