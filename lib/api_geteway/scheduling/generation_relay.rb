# frozen_string_literal: true

require "logger"
require "securerandom"

module APIGeteway
  module Scheduling
    class GenerationRelay
      POLL_INTERVAL = ENV.fetch("SCHEDULE_GENERATION_POLL_INTERVAL", "3").to_i
      BATCH_SIZE = ENV.fetch("SCHEDULE_GENERATION_BATCH_SIZE", "3").to_i

      def initialize(jobs:, generate:, logger: nil)
        raise ArgumentError, "SCHEDULE_GENERATION_POLL_INTERVAL must be positive" unless POLL_INTERVAL.positive?
        raise ArgumentError, "SCHEDULE_GENERATION_BATCH_SIZE must be between 1 and 20" unless (1..20).cover?(BATCH_SIZE)

        @jobs = jobs
        @generate = generate
        @logger = logger || Logger.new($stdout)
        @worker_id = "schedule-generation-#{Process.pid}-#{SecureRandom.hex(6)}"
      end

      def run
        @logger.info "[schedule_generation] worker started"
        loop do
          process_batch
          # A completed poll (including an empty queue) proves the loop is advancing.
          File.write(ENV.fetch("WORKER_HEARTBEAT_PATH", "/tmp/milk-worker-heartbeat"), Time.now.to_i.to_s)
          sleep POLL_INTERVAL
        end
      rescue Interrupt, SignalException
        @logger.info "[schedule_generation] worker stopping"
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
        candidates.each { |run| @generate.call(run_id: run.id, worker_id: @worker_id) }
        candidates.size
      rescue StandardError => error
        @logger.error("[schedule_generation] worker batch failed", exception_class: error.class.name)
        0
      end
    end
  end
end
