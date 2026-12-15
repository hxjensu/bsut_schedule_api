# frozen_string_literal: true

require "securerandom"
require "json"
require "api_geteway/observability/client_ip"

module APIGeteway
  module Observability
    # Rack middleware: captures per-request metadata and ships to AsyncSink.
    # Request path cost: O(1) — no I/O, no whois, no blocking.
    #
    # Hardened: wraps @app.call in begin/rescue/ensure so failed requests
    # (exceptions that propagate up from the action layer) are still recorded
    # in the access log with status=500 and the exception class name. The
    # exception is re-raised afterward so the outer ErrorLogger middleware
    # handles it.
    #
    # Query values are never logged: arbitrary names can contain credentials or PII.
    class AccessLogger
      def initialize(app, trusted_proxies: [])
        @app       = app
        @client_ip = APIGeteway::Observability::ClientIp.new(trusted_proxies)
        @sink      = nil
      end

      def call(env)
        started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        request_id = valid_request_id(env["HTTP_X_REQUEST_ID"]) || SecureRandom.uuid

        env["HTTP_X_REQUEST_ID"] = request_id   # propagate downstream

        error_class = nil
        begin
          status, headers, body = @app.call(env)
        rescue StandardError => exception
          error_class = exception.class.name
          status      = 500
          raise
        ensure
          # status may be nil if the inner app returned nil/non-array (middleware bug).
          # Use 0 as a sentinel so the access event is logged and the anomaly visible.
          status ||= 0

          duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round(2)
          account     = env["api_geteway.current_account"]

          event = {
            ts:          Time.now.utc.iso8601(3),
            request_id:  request_id,
            method:      env["REQUEST_METHOD"],
            path:        env["PATH_INFO"],
            query:       sanitize_query(env["QUERY_STRING"]),
            status:      status,
            duration_ms: duration_ms,
            ip:          @client_ip.resolve(env),
            account_id:  account&.id,
            role:        account&.role,
            user_agent:  env["HTTP_USER_AGENT"],
            error:       error_class,
          }.compact

          sink.push(event)
        end

        # Only reached on success (exception re-raises past this point).
        # Echo request_id header (Rack 3: lowercase keys).
        headers = headers.merge("x-request-id" => request_id)
        [status, headers, body]
      end

      private

      def sink
        @sink ||= Hanami.app["observability_sink"]
      end

      # Preserve the fact that a query was supplied, without storing its contents.
      def sanitize_query(query_string)
        return nil if query_string.to_s.empty?
        "[omitted]"
      end

      def valid_request_id(value)
        candidate = value.to_s
        return if candidate.empty? || candidate.bytesize > 128
        return unless candidate.match?(/\A[A-Za-z0-9._:-]+\z/)

        candidate
      end
    end
  end
end
