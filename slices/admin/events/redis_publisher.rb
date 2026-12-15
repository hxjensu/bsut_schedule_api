# auto_register: false
# frozen_string_literal: true

require "json"

module Admin
  module Events
    # Publishes write events to the Redis "admin:events" pub/sub channel.
    # Uses the SHARED Redis singleton for PUBLISH only (non-blocking, safe to share).
    # The SSE subscriber uses its own dedicated connection.
    #
    # Payload (stable core — later phases may only ADD fields, never remove):
    #   { resource, action, id, account_id, at }
    class RedisPublisher
      CHANNEL = "admin:events"

      def initialize(redis:)
        @redis = redis
      end

      def call(payload)
        event = {
          resource:   payload[:resource].to_s,
          action:     payload[:action].to_s,
          id:         payload[:id]&.to_s,
          account_id: payload[:account_id].to_s,
          at:         Time.now.utc.iso8601,
        }
        # Optional additive fields — present only when supplied by the caller.
        # Stable core (resource, action, id, account_id, at) is always present
        # so existing event consumers are unaffected.
        event[:status] = payload[:status].to_s if payload.key?(:status)
        event[:reason] = payload[:reason].to_s if payload.key?(:reason)
        @redis.publish(CHANNEL, JSON.generate(event))
      rescue StandardError
        nil  # never let publish failure break the triggering write
      end
    end
  end
end
