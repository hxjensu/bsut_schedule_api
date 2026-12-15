# auto_register: false
# frozen_string_literal: true

module APIGeteway
  module Observability
    # Outermost Rack middleware — the last line of defence.
    #
    # Catches any exception that escapes all inner layers (action pre-build errors,
    # middleware crashes, re-raised exceptions from the ErrorHandling concern), logs
    # it via the app logger, and returns a clean JSON 500.
    #
    # Rescues Exception (not just StandardError) so that LoadError / ScriptError
    # from lazy-loaded components during a request are also caught and return JSON
    # instead of reaching Puma's HTML error handler. Signals and SystemExit are
    # intentionally re-raised so process lifecycle is unaffected.
    class ErrorLogger
      CONTENT_TYPE = "application/json"
      BODY_500     = [{ error: "Internal server error" }.to_json].freeze
      BODY_404     = [{ error: "Not found" }.to_json].freeze
      BODY_405     = [{ error: "Method not allowed" }.to_json].freeze
      BODY_400     = [{ error: "Malformed request body" }.to_json].freeze

      def initialize(app)
        @app = app
      end

      def call(env)
        @app.call(env)
      rescue Exception => exception # rubocop:disable Lint/RescueException
        # Re-raise signals and system exit so process lifecycle is unaffected.
        raise if exception.is_a?(SignalException) || exception.is_a?(SystemExit)

        # Routing misses and a malformed request body are client errors — return the
        # correct status without logging (this is noise, not an incident).
        return [404, { "content-type" => CONTENT_TYPE }, BODY_404] if exception.is_a?(Hanami::Router::NotFoundError)
        return [405, { "content-type" => CONTENT_TYPE }, BODY_405] if exception.is_a?(Hanami::Router::NotAllowedError)
        return [400, { "content-type" => CONTENT_TYPE }, BODY_400] if exception.is_a?(Hanami::Middleware::BodyParser::BodyParsingError)

        _log(exception, env)
        [500, { "content-type" => CONTENT_TYPE }, BODY_500]
      end

      private

      def _log(exception, env)
        # Exception text can contain credentials; retain class and backtrace only.
        Hanami.app["logger"].error(
          "Exception reached outermost ErrorLogger",
          exception_class: exception.class.name,
          method:     env["REQUEST_METHOD"],
          path:       env["PATH_INFO"],
          # Set by AccessLogger before this request reaches the action layer — carrying
          # it here lets a 500 be joined back to its access-log line directly, instead of
          # by timestamp/path proximity (security review 2026-07-12 §5/6).
          request_id: env["HTTP_X_REQUEST_ID"],
          # Must stay an Array — dry-logger's formatter calls `.map` on this field.
          backtrace:  exception.backtrace&.first(15),
        )
      rescue StandardError => log_error
        # Last resort: if the structured logger is broken, write raw to stderr
        # so the failure is never completely invisible.
        warn "[ErrorLogger] Logger raised #{log_error.class}"
        nil
      end
    end
  end
end
