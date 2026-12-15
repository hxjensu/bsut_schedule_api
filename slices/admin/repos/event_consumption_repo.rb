# frozen_string_literal: true

module Admin
  module Repos
    class EventConsumptionRepo < Admin::DB::Repo
      commands :create

      # Record delivery inside the same database transaction as the consumer's
      # domain mutation. A unique consumer/event pair makes redelivery safe:
      # callers skip their handler when this returns false, then acknowledge
      # the already-applied stream message.
      def claim_once(consumer:, event_id:)
        consumer_name = consumer.to_s.strip
        stable_event_id = event_id.to_s.strip
        raise ArgumentError, "consumer and event_id are required" if consumer_name.empty? || stable_event_id.empty?

        event_consumptions.command(:create).call(
          consumer: consumer_name,
          event_id: stable_event_id,
          processed_at: Time.now
        )
        true
      rescue Sequel::UniqueConstraintViolation, ROM::SQL::UniqueConstraintError
        false
      end
    end
  end
end
