# frozen_string_literal: true

module Admin
  module Actions
    module Uploads
      class Destroy < Admin::Action
        include Deps[operation: "excel.delete"]

        def handle(request, response)
          result = operation.call(id: request.params[:id].to_i)

          case result
          in Success[:deleted]
            response.status = 204
          in Failure[:not_found]
            response.status = 404
            response.body = { error: "Not Found" }.to_json
          end
        end
      end
    end
  end
end
