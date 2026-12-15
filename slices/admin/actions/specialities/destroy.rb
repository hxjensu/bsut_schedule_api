# frozen_string_literal: true

module Admin
  module Actions
    module Specialities
      class Destroy < Admin::Action
        include Deps[
          repo: "repos.speciality_repo",
          validation_contract: "contracts.specialities.delete_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          result = repo.delete_with_dependency_check(request.params[:id])

          if result[:status] == :missing
            response.status = 404
            response.body = { error: "Speciality not found" }.to_json
            return
          end

          if result[:status] == :blocked
            response.status = 409
            response.body = {
              error: "Speciality has dependent records",
              dependencies: result[:dependencies]
            }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = result[:speciality].to_h

          response.status = 204
        rescue Sequel::ForeignKeyConstraintViolation
          response.status = 409
          response.body = { error: "Speciality has dependent records" }.to_json
        end
      end
    end
  end
end
