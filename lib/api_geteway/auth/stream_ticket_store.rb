# frozen_string_literal: true

require "securerandom"

module APIGeteway
  module Auth
    # Server-side store for opaque, single-use SSE tickets, backed by Redis. EventSource
    # cannot set an Authorization header, so instead of putting the long-lived access JWT
    # in the /admin/stream query string — where it persists in any reverse-proxy access log
    # that isn't scrubbing it (security review 2026-07-12 §3.3) — the client exchanges its
    # Bearer token for one of these via POST /admin/stream/ticket. The ticket is deleted on
    # first use and expires on its own shortly after, so a leaked log line is worthless.
    class StreamTicketStore
      PREFIX = "stream_ticket"

      attr_reader :ttl

      def initialize(redis:, ttl:)
        @redis = redis
        @ttl = Integer(ttl)
      end

      # Mints a new ticket bound to the account's role and returns it.
      def issue(role:)
        ticket = SecureRandom.urlsafe_base64(32)
        @redis.setex(key(ticket), @ttl, role.to_s)
        ticket
      end

      # Validates and consumes the ticket in one step. Returns the bound role, or nil if
      # the ticket is unknown, expired, or already redeemed.
      def redeem(ticket)
        return nil if ticket.nil? || ticket.to_s.empty?

        role = @redis.get(key(ticket))
        return nil unless role

        @redis.del(key(ticket))
        role
      end

      private

      def key(ticket) = "#{PREFIX}:#{ticket}"
    end
  end
end
