# auto_register: false
# frozen_string_literal: true

module APIGeteway
  # Immutable per-request value object passed to Presenters so they can:
  #   - Build absolute URLs (HATEOAS links, affordance hrefs)
  #   - Gate affordances on the caller's RBAC permissions
  #
  # Built in the `present` action helper from the live request + current_account.
  # When `authorizer` is nil (e.g. public/auth slice), `allowed?` always returns false
  # so affordances are simply omitted — no crash.
  PresenterContext = Data.define(:base_url, :current_account, :authorizer) do
    # Prepends base_url to an absolute path string.
    def url(path) = "#{base_url}#{path}"

    # Returns true when the current principal is permitted to perform `action`
    # on `resource`.  Uses the injected authorizer (same object admin actions
    # already rely on) so no extra policy logic is duplicated here.
    #
    # `action` must be a symbol (:read, :create, :update, :delete).
    def allowed?(resource, action)
      return false unless authorizer && current_account

      authorizer.authorize!(
        current_account,
        resource: resource.to_s,
        action:   action.to_sym,
        id:       nil,
        params:   {}
      )
      true
    rescue Admin::Authorization::Forbidden, StandardError
      false
    end
  end
end
