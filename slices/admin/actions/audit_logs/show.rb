# frozen_string_literal: true

module Admin
  module Actions
    module AuditLogs
      # GET /admin/audit_logs/:id — super_admin only.
      class Show < Admin::Action
        include Deps[
          repo:      "repos.audit_log_repo",
          presenter: "presenters.audit_log_presenter"
        ]

        def handle(request, response)
          unless current_account.super_admin?
            response.status = 403
            response.body   = { error: "forbidden" }.to_json
            return
          end

          record = repo.fetch(request.params[:id].to_i)
          unless record
            response.status = 404
            response.body   = { error: "audit log not found" }.to_json
            return
          end

          present(request, response, presenter, record)
        end
      end
    end
  end
end
