# auto_register: false
# frozen_string_literal: true

module Portal
  class Action < APIGeteway::Action
    include Portal::Actions::Concerns::ResponseHelpers
    include Portal::Actions::Concerns::ContractRunner
    include Deps["auth.token_codec"]
    include APIGeteway::Auth::OptionalTokenAuthentication
    before :set_content_type

    private

    def set_content_type(_req, res)
      res.format = :json
    end
  end
end
