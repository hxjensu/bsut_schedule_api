# frozen_string_literal: true

require "securerandom"

module APIGeteway
  module Outbox
    # Background relay: polls pending event_outbox rows and publishes them to Redis.
    # Designed to run as a separate process alongside Puma.
    # Uses FOR UPDATE SKIP LOCKED — safe to run multiple relay instances concurrently.
    class Relay
      POLL_INTERVAL = 5   # seconds between sweeps
      BATCH_SIZE    = 20

      def initialize(outbox_repo:, redis:, logger: nil, stream_key: ENV["OUTBOX_STREAM_KEY"].to_s.strip,
                     stream_maxlen: ENV.fetch("OUTBOX_STREAM_MAXLEN", "100000"))
        @outbox = outbox_repo
        @redis  = redis
        @logger = logger || Logger.new($stdout)
        @stream_key = stream_key unless stream_key.to_s.empty?
        @stream_maxlen = Integer(stream_maxlen)
        raise ArgumentError, "stream_maxlen must be positive" unless @stream_maxlen.positive?
        @worker_id = "relay-#{Process.pid}-#{SecureRandom.hex(8)}"
      end

      def run
        @logger.info "[outbox_relay] started worker=#{@worker_id}"
        loop do
          process_batch
          # A completed poll (including an empty queue) proves the loop is advancing.
          File.write(ENV.fetch("WORKER_HEARTBEAT_PATH", "/tmp/milk-worker-heartbeat"), Time.now.to_i.to_s)
          sleep POLL_INTERVAL
        end
      rescue Interrupt, SignalException
        @logger.info "[outbox_relay] shutting down worker=#{@worker_id}"
      end

      # One-shot drain — usable as a cron task or rake task
      def drain
        loop do
          count = process_batch
          break if count.zero?
        end
      end

      private

      def process_batch
        rows = @outbox.claim_batch(limit: BATCH_SIZE, worker_id: @worker_id)
        MilkDiscovery.heartbeat! if ENV["DISCOVERY_ENABLED"] == "1"
        return 0 if rows.empty?

        rows.each { |row| publish_row(row) }
        rows.size
      rescue StandardError => e
        @logger.error "[outbox_relay] claim_batch failed exception_class=#{e.class.name}"
        0
      end

      def publish_row(row)
        publish_stream(row) if @stream_key
        @redis.publish(row[:channel], row[:payload].to_json)
        @outbox.mark_published(row[:id], worker_id: @worker_id)
        @logger.info "[outbox_relay] published id=#{row[:id]} channel=#{row[:channel]}"
      rescue StandardError => e
        @outbox.mark_failed(row[:id], error: e.class.name, worker_id: @worker_id)
        @logger.warn "[outbox_relay] failed id=#{row[:id]} exception_class=#{e.class.name}"
      end

      def publish_stream(row)
        @redis.xadd(@stream_key, {
          "event_id" => row[:id].to_s,
          "channel" => row[:channel].to_s,
          "payload" => row[:payload].to_json
        }, id: "*", maxlen: @stream_maxlen, approximate: true)
      end
    end
  end
end
