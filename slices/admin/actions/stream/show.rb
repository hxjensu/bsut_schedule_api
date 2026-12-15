# frozen_string_literal: true

require "json"
require "redis"

module Admin
  module Actions
    module Stream
      # GET /admin/stream?ticket=<ticket>
      #
      # SSE endpoint for real-time admin push notifications.
      #
      # AUTH: EventSource cannot set the Authorization header, so instead of putting the
      # long-lived access JWT itself in the query string (where it would persist in any
      # access log not scrubbing it — security review 2026-07-12 §3.3), the client first
      # exchanges its Bearer token for a single-use ticket via POST /admin/stream/ticket
      # and opens the stream with that. The ticket is redeemed (deleted) on first use and
      # expires on its own shortly after, so a log line capturing it is worthless.
      #
      # THREADS: Each open connection holds one Puma thread. The subscriber uses a
      # DEDICATED Redis connection (never the shared singleton) so subscribe's
      # blocking call does not starve other Redis users. For >5 concurrent admins,
      # bump HANAMI_MAX_THREADS. Upgrade path: separate Falcon/async process.
      #
      # NOTE: Deliberately does NOT inherit from Admin::Action — that base class
      # unconditionally includes Admin::Actions::Concerns::Authorization, which
      # registers a `before :authorize_request!` hook that reads the Bearer header.
      # EventSource cannot set arbitrary headers, so we authenticate via query param.
      class Show < APIGeteway::Action
        include Deps[ticket_store: "auth.stream_ticket_store"]

        ADMIN_ROLES    = %w[super_admin faculty_admin kafedra_admin scheduler].freeze
        HEARTBEAT_SECS = 25
        CHANNEL        = "admin:events"

        def handle(request, response)
          ticket = request.params[:ticket].to_s
          if ticket.empty?
            response.status = 401
            response.body   = JSON.generate(error: "Missing ticket")
            return
          end

          role = ticket_store.redeem(ticket)
          if role.nil?
            response.status = 401
            response.body   = JSON.generate(error: "Invalid or expired ticket")
            return
          end

          unless ADMIN_ROLES.include?(role)
            response.status = 403
            response.body   = JSON.generate(error: "Admin role required")
            return
          end

          response.headers["Content-Type"]      = "text/event-stream"
          response.headers["Cache-Control"]     = "no-cache"
          response.headers["X-Accel-Buffering"] = "no"
          response.headers["Connection"]        = "keep-alive"

          # Dedicated subscriber connection — subscribe is blocking and must NOT
          # use the shared Deps["redis"] singleton (which is used for publish).
          redis_url = Hanami.app["settings"].redis_url
          redis_sub = Redis.new(url: redis_url)

          body = Enumerator.new do |yielder|
            begin
              # redis-rb's Subscription has no ping/pong callback — subscribe with a
              # timeout instead. subscribe_with_timeout returns (without raising) once
              # HEARTBEAT_SECS pass with no message, so re-subscribing in a loop and
              # emitting a comment on each timeout is the heartbeat.
              loop do
                redis_sub.subscribe_with_timeout(HEARTBEAT_SECS, CHANNEL) do |on|
                  on.message do |_channel, message|
                    yielder << "data: #{message}\n\n"
                  end
                end
                yielder << ": heartbeat\n\n"
              end
            rescue Redis::BaseConnectionError, IOError, Errno::EPIPE
              # client disconnected — clean exit
            ensure
              redis_sub.close rescue nil
            end
          end

          # Hanami::Action::Response#body= only accepts a String or a
          # Rack::Files::BaseIterator — anything else is passed through
          # Rack::Response#write, which calls #to_s on it. For a streaming
          # Enumerator that silently replaces the SSE stream with its own
          # "#<Enumerator:0x...>" inspect string instead of iterating it.
          # Bypass the override with Rack::Response's own plain attr_writer,
          # which Rack expects arbitrary Enumerable/#call bodies to use directly.
          # (Leading :: is required — Hanami::Action defines its own nested
          # `Rack` constant for internal file-sending, which would otherwise
          # shadow the top-level `rack` gem here.)
          ::Rack::Response.instance_method(:body=).bind_call(response, body)
          # An indefinite stream has no known length — clear it so `finish` doesn't
          # emit a stale/incorrect Content-Length header that would truncate the SSE
          # connection at whatever byte count happened to be cached beforehand.
          response.length = nil
        end
      end
    end
  end
end
