# auto_register: false
# frozen_string_literal: true

require "dry/inflector"

module Admin
  class Action < APIGeteway::Action
    include Admin::Actions::Concerns::ResponseHelpers
    include Admin::Actions::Concerns::ContractRunner
    include Admin::Actions::Concerns::Resourceful
    include Deps["auth.token_codec", authorizer: "authorization.authorizer"]
    include APIGeteway::Auth::TokenAuthentication
    include APIGeteway::Auth::PasswordChangeGate
    include Admin::Actions::Concerns::Authorization

    before :set_content_type

    # Maps action class-name suffixes to fine-grained capability actions.
    # :read is the default for anything not in this map (Index, Show, etc.).
    ACTION_MAP = {
      "Create"  => :create,
      "Update"  => :update,
      "Destroy" => :delete
    }.freeze
    AUTH_INFLECTOR = Dry::Inflector.new

    class << self
      # Override the inferred (resource, action) pair when the class name does not map
      # cleanly — e.g. a GET entrypoint that should be treated as a read, or a custom
      # action for a self-service resource.
      def authorize_as(resource:, action:)
        @authorization_descriptor = { resource: resource.to_s, action: action.to_sym }
      end

      def authorization_descriptor
        @authorization_descriptor ||= infer_authorization_descriptor
      end

      private

      def infer_authorization_descriptor
        segments = name.to_s.split("::")
        {
          resource: AUTH_INFLECTOR.underscore(segments[-2].to_s),
          action: ACTION_MAP.fetch(segments[-1], :read)
        }
      end
    end

    private

    def exception_handler(error)
      case error.class.name
      when "Admin::Repos::EventTransferRepo::Conflict" then :render_placement_conflict
      when "Admin::Repos::EventTransferRepo::Invalid" then :render_placement_invalid
      else super
      end
    end

    def render_placement_conflict(_request, response, _error)
      response.status = 409
      response.body = { errors: { slot_taken: ["calendar placement conflicts with the timetable"] } }.to_json
    end

    def render_placement_invalid(_request, response, _error)
      response.status = 422
      response.body = { errors: { invalid_calendar: ["calendar placement is invalid"] } }.to_json
    end

    def set_content_type(req, res)
      res.headers["Content-Type"] = "application/vnd.api+json"
    end
  end
end
