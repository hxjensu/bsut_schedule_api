# auto_register: false
# frozen_string_literal: true

module Map
  # Deliberately requires only authentication, not resource-level RBAC: every
  # route here is read-only wayfinding data (buildings, rooms, floors, routing)
  # meant to be reachable by any signed-in account, including the tightly-scoped
  # teacher/student self-service roles that are closed-by-default everywhere
  # else in the system.
  class Action < APIGeteway::Action
    include Map::Actions::Concerns::ResponseHelpers
    include Deps["auth.token_codec"]
    include APIGeteway::Auth::TokenAuthentication

    before :set_content_type
    before :authenticate!

    private

    def set_content_type(req, res)
      res.headers["Content-Type"] = "application/vnd.api+json"
    end
  end
end
