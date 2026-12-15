# auto_register: false
# frozen_string_literal: true

module Authentication
  # Base for endpoints that require a valid access token (e.g. account management).
  # Verification runs as a `before` hook; `current_account` is then available.
  # The PasswordChangeGate concern enforces the must_change_password flag — mark
  # exempt actions with `skip_password_change_gate!` at the class level.
  class AuthenticatedAction < Authentication::Action
    include Deps["auth.token_codec"]
    include APIGeteway::Auth::TokenAuthentication
    include APIGeteway::Auth::PasswordChangeGate
  end
end
