# frozen_string_literal: true

module APIGeteway
  module Outbox
    # Small Redis Streams consumer-group adapter. Domain consumers provide the
    # handler; this class owns bounded reads and explicit acknowledgements.
    class StreamConsumer
      DEFAULT_BATCH_SIZE = 20
      DEFAULT_BLOCK_MS = 1_000

      attr_reader :stream, :group, :consumer

      def initialize(redis:, stream:, group:, consumer:, batch_size: DEFAULT_BATCH_SIZE, block_ms: DEFAULT_BLOCK_MS, logger: nil)
        @redis = redis
        @stream = stream.to_s
        @group = group.to_s
        @consumer = consumer.to_s
        @batch_size = Integer(batch_size)
        @block_ms = Integer(block_ms)
        raise ArgumentError, "stream, group and consumer are required" if [@stream, @group, @consumer].any?(&:empty?)
        raise ArgumentError, "batch_size must be positive" unless @batch_size.positive?
        raise ArgumentError, "block_ms must be positive" unless @block_ms.positive?

        @logger = logger
      end

      def ensure_group(start_id: "0-0")
        @redis.xgroup(:create, @stream, @group, start_id, mkstream: true)
      rescue Redis::CommandError => e
        raise unless e.message.include?("BUSYGROUP")

        false
      end

      # Yields [message_id, fields] pairs. No message is acknowledged here;
      # callers must call acknowledge after the domain mutation commits.
      def read
        result = @redis.xreadgroup(@group, @consumer, [@stream], [">"], count: @batch_size, block: @block_ms)
        Array(result&.first&.last).each { |message| yield(message[0], message[1]) }
      end

      def acknowledge(message_id)
        @redis.xack(@stream, @group, message_id)
      end

      # Processes one bounded read while keeping the transaction boundary in
      # the domain repository. The handler is not called for a duplicate event,
      # but that redelivery is still acknowledged after the transaction block
      # returns. Any exception skips acknowledgement and leaves the message
      # pending for retry or claim_pending recovery.
      def process(consumption_repo:, transaction:, &handler)
        raise ArgumentError, "transaction and handler are required" unless transaction.respond_to?(:call) && handler

        read do |message_id, fields|
          process_entry(message_id, fields, consumption_repo:, transaction:, handler:)
        end
      end

      # Claims a bounded set of deliveries that have been idle long enough and
      # processes them before a caller starts reading new messages. Redis does
      # not return the original consumer's fields from XPENDING, so the claim
      # result is the authoritative payload passed to the handler.
      def process_pending(consumption_repo:, transaction:, min_idle_ms:, count: @batch_size, &handler)
        raise ArgumentError, "transaction and handler are required" unless transaction.respond_to?(:call) && handler

        idle_ms = Integer(min_idle_ms)
        pending_count = bounded_count(count)
        pending_ids = pending(count: pending_count).filter_map do |entry|
          entry["entry_id"] || entry[:entry_id] || entry["message_id"] || entry[:message_id] || entry[0]
        end
        claim_pending(message_ids: pending_ids.first(pending_count), min_idle_ms: idle_ms).each do |message_id, fields|
          process_entry(message_id, fields, consumption_repo:, transaction:, handler:)
        end
      end

      # Returns messages previously delivered to this group but idle long
      # enough to be reclaimed by a recovery worker.
      def pending(count: @batch_size)
        @redis.xpending(@stream, @group, "-", "+", bounded_count(count))
      end

      # Reassign abandoned deliveries to this consumer. The caller still owns
      # transaction boundaries and must acknowledge each message after commit.
      def claim_pending(message_ids:, min_idle_ms:)
        ids = Array(message_ids).map(&:to_s).reject(&:empty?)
        return [] if ids.empty?

        idle_ms = Integer(min_idle_ms)
        raise ArgumentError, "min_idle_ms must not be negative" if idle_ms.negative?

        @redis.xclaim(@stream, @group, @consumer, idle_ms, ids)
      end

      private

      def process_entry(message_id, fields, consumption_repo:, transaction:, handler:)
        event_id = fields["event_id"] || fields[:event_id] || message_id
        transaction.call do
          if consumption_repo.claim_once(consumer: @consumer, event_id: event_id)
            handler.call(message_id, fields)
          end
        end
        acknowledge(message_id)
      end

      def bounded_count(value)
        count = Integer(value)
        raise ArgumentError, "count must be between 1 and 1000" unless (1..1_000).cover?(count)

        count
      end
    end
  end
end
