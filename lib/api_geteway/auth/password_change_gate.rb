# frozen_string_literal: true

module APIGeteway
  module Auth
    # Concern that enforces the must_change_password flag on every authenticated
    # endpoint. When the flag is true in the JWT claims, the account is blocked with
    # 403 on every endpoint EXCEPT:
    #   POST /auth/password   — the password-change endpoint itself
    #   DELETE /auth/sessions — logout (always permitted so the account can escape)
    #
    # Gate is enforced from the claim in the token (no DB hit). The password-change
    # operation clears the flag in the DB AND immediately rotates the refresh token,
    # issuing a new access token whose claim has must_change_password: false. Old
    # refresh tokens from other sessions are revoked, so they cannot bypass the gate
    # by refreshing.
    #
    # Usage — include in any action base that already wires TokenAuthentication, and
    # mark exempt actions with `skip_password_change_gate!` at the class level:
    #
    #   class PasswordsUpdate < AuthenticatedAction
    #     skip_password_change_gate!
    #     ...
    #   end
    module PasswordChangeGate
      def self.included(base)
        base.extend(ClassMethods)
        base.before :enforce_password_change_gate!
      end

      module ClassMethods
        def skip_password_change_gate!
          @skip_password_change_gate = true
        end

        def skip_password_change_gate?
          @skip_password_change_gate == true
        end
      end

      private

      def enforce_password_change_gate!(_request, _response)
        return if self.class.skip_password_change_gate?
        return unless current_account&.must_change_password

        halt 403, {
          error:   "password_change_required",
          message: "You must change your password before using this endpoint."
        }.to_json
      end
    end
  end
end
