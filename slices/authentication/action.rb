# auto_register: false
# frozen_string_literal: true

module Authentication
  class Action < APIGeteway::Action
    include Authentication::Actions::Concerns::ResponseHelpers
    include Authentication::Actions::Concerns::ContractRunner

    before :set_content_type

    private

    def set_content_type(_request, response)
      response.headers["Content-Type"] = "application/json"
    end
  end
end
