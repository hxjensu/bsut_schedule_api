# frozen_string_literal: true

module Authentication
  module Actions
    module Accounts
      # DELETE /auth/accounts/:id — super_admin removes an account (scopes cascade).
      class Destroy < Authentication::AuthenticatedAction
        include Deps[repo: "repos.account_repo"]

        def handle(request, response)
          require_role!("super_admin")

          if request.params[:id].to_s == current_account.id.to_s
            return render_json(response, { error: "cannot delete your own account" }, status: 422)
          end

          result = repo.delete_with_upload_guard(request.params[:id], actor_id: current_account.id)

          return render_json(response, { error: "forbidden" }, status: 403) if result[:status] == :forbidden
          return render_json(response, { error: "cannot delete your own account" }, status: 422) if result[:status] == :self_lockout

          if result[:status] == :missing
            return render_json(response, { error: "account not found" }, status: 404)
          end

          if result[:status] == :blocked
            return render_json(response, {
              error: "account owns uploaded files",
              dependencies: result[:dependencies]
            }, status: 409)
          end

          response.status = 204
        rescue Sequel::ForeignKeyConstraintViolation
          render_json(response, { error: "account has dependent records" }, status: 409)
        end
      end
    end
  end
end
