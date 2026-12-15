# frozen_string_literal: true
require "json"
module APIGeteway
  module Actions
    module Health
      class Show < Hanami::Action
        def handle(_request, response)
          healthy = begin
            Hanami.app["db.rom"].gateways[:default].connection.fetch("SELECT 1").first
            Hanami.app["redis"].ping == "PONG"
          rescue StandardError
            false
          end
          response.status = healthy ? 200 : 503
          response.headers["Content-Type"] = "application/json"
          response.body = JSON.generate(status: healthy ? "ready" : "unavailable")
        end
      end
    end
  end
end
