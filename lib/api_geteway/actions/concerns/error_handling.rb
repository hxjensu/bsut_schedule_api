# auto_register: false
# frozen_string_literal: true

module APIGeteway
  module Actions
    module Concerns
      # Shared null-safe exception handler for all Hanami actions.
      #
      # Hanami::Action#call initialises `request` and `response` to nil, then assigns
      # them inside a catch block. If an exception is raised *before* those assignments
      # (e.g. during Params.new or build_request), the framework calls
      # _handle_exception(nil, nil, exception). A handler that calls `response.status=`
      # on nil produces a secondary NoMethodError that masks the real one.
      #
      # Logging strategy:
      #   - nil response  → re-raise WITHOUT logging. The outermost ErrorLogger
      #                      middleware will catch and log it exactly once.
      #   - non-nil       → log NOW because the exception is swallowed here and
      #                      will never reach ErrorLogger.
      module ErrorHandling
        def handle_unique_violation(_request, response, _exception)
          return unless response

          response.format = :json
          response.status = 422
          response.body   = { errors: { base: ["already exists"] } }.to_json
        end

        # Catches driver-level failures (bad encoding, malformed literals, statement
        # timeouts, ...) that would otherwise surface as a bare 500. These stem from
        # request input the app never validated at the contract layer, so a 422 is the
        # right client-facing status even though we can't name the exact invalid field.
        def handle_database_error(request, response, exception)
          return handle_standard_error(request, response, exception) if response.nil?

          _log_exception(exception, request)

          response.format = :json
          response.status = 422
          response.body   = { errors: { base: ["request could not be processed"] } }.to_json
        end

        def handle_standard_error(request, response, exception)
          if response.nil?
            # Error occurred before build_response — re-raise so the outermost
            # ErrorLogger middleware produces the HTTP 500 and logs the event.
            # Do NOT log here; doing so would create a duplicate entry for the
            # same exception (once here, once in ErrorLogger).
            raise exception
          end

          # Exception is swallowed at the action layer (response written, nothing
          # propagates). Log before writing the response because ErrorLogger will
          # never see this exception.
          # Exception text can contain credentials; retain class and backtrace only.
          _log_exception(exception, request)

          response.format = :json
          response.status = 500
          response.body   = { error: "Internal server error" }.to_json
        end

        private

        def _log_exception(exception, request = nil)
          payload = {
            exception_class: exception.class.name,
            # dry-logger's formatter calls `.map` on this field internally — it
            # must stay an Array (a previous `.join("\n")` here turned it into a
            # String, which crashed the logger itself while trying to report the
            # original exception).
            backtrace:       exception.backtrace&.first(15),
          }

          if request
            payload[:request_id] = request.env["HTTP_X_REQUEST_ID"]
            payload[:method]     = request.env["REQUEST_METHOD"]
            payload[:path]       = request.env["PATH_INFO"]
          end

          Hanami.app["logger"].error("Unhandled exception", **payload)
        rescue StandardError => log_error
          # Logging infrastructure failure (e.g. logger component not registered,
          # log file unwritable). Fall back to stderr so the failure is visible
          # without masking the original exception.
          warn "[ErrorHandling] Logger raised #{log_error.class}"
          nil
        end
      end
    end
  end
end
