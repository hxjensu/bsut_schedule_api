# frozen_string_literal: true

module Admin
  module Actions
    module Teachers
      class Update < Admin::Action
        include Deps[
          repo: "repos.teacher_repo",
          field_policy: "teachers.field_policy",
          validation_contract: "contracts.teachers.update_contract",
          presenter: "presenters.teacher_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          policy_result = field_policy.call(
            account: current_account,
            params: request.params[:teacher].to_h
          )

          unless policy_result.success?
            response.status = 403
            rejected = policy_result.failure.last.join(", ")
            response.body = { errors: [{ detail: "Forbidden fields for your role: #{rejected}" }] }.to_json
            return
          end

          teacher = repo.update_with_associations(request.params[:id], policy_result.value!)

          unless teacher
            response.status = 404
            response.body = { error: "Teacher not found" }.to_json
            return
          end

          present(request, response, presenter, teacher)
        end
      end
    end
  end
end
