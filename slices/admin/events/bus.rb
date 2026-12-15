# auto_register: false
# frozen_string_literal: true

module Admin
  module Events
    # Minimal synchronous publish/subscribe bus (Observer pattern) — keeps cross-cutting
    # concerns like audit logging decoupled from the actions that trigger them, without
    # pulling in an external event-bus dependency.
    class Bus
      def initialize
        @subscribers = Hash.new { |hash, key| hash[key] = [] }
      end

      # A listener is anything responding to #call(payload).
      def subscribe(event_name, listener)
        @subscribers[event_name] << listener
        self
      end

      def publish(event_name, payload = {})
        @subscribers[event_name].each { |listener| listener.call(payload) }
        nil
      end
    end
  end
end
