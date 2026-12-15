# frozen_string_literal: true

module Authentication
  module Actions
    module Sessions
      # POST /auth/sessions — login. Verifies credentials then issues a token pair.
      class Create < Authentication::Action
        # Failures worth a first-class security event, not just a generic 401 line in
        # the access log — an incident responder needs "these N accounts were targeted"
        # queryable, not just "many 401s from IP X" (security review 2026-07-12 §5/6).
        CREDENTIAL_FAILURES = %i[invalid_credentials account_disabled].freeze

        include Deps[
          authenticate: "operations.authenticate",
          issue_tokens: "operations.issue_tokens"
        ]

        def handle(request, response)
          result = authenticate.call(request.params.to_h)
                               .bind { |account| issue_tokens.call(account) }

          if result.success?
            render_json(response, result.value!, status: 201)
          else
            log_auth_failure(request, result.failure) if CREDENTIAL_FAILURES.include?(result.failure)
            render_failure(response, result.failure)
          end
        end

        private

        def log_auth_failure(request, reason)
          Hanami.app["logger"].warn(
            "auth_failure",
            reason:     reason.to_s,
            email:      request.params[:email].to_s.downcase.strip,
            ip:         APIGeteway::Observability::ClientIp.resolve(request.env),
            request_id: request.env["HTTP_X_REQUEST_ID"]
          )
        end
      end
    end
  end
end
