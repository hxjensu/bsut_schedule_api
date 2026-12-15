# frozen_string_literal: true

module Admin
  module Actions
    module AuditLogs
      # GET /admin/audit_logs — super_admin only. Filters: entity_type, entity_id,
      # user_id, date_from, date_to. The audit trail is append-only; there is no
      # create/update/destroy surface here, only read.
      class Index < Admin::Action
        include Deps[
          repo:                 "repos.audit_log_repo",
          validation_contract:  "contracts.audit_logs.index_contract",
          presenter:            "presenters.audit_log_presenter"
        ]

        def handle(request, response)
          unless current_account.super_admin?
            response.status = 403
            response.body   = { error: "forbidden" }.to_json
            return
          end
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          p = request.params
          logs = repo.filtered(
            entity_type: p[:entity_type],
            entity_id:   p[:entity_id],
            user_id:     p[:user_id],
            date_from:   p[:date_from],
            date_to:     p[:date_to],
            page:        (p[:page] || 1).to_i,
            per_page:    (p[:per_page] || 50).to_i
          )
          present(request, response, presenter, logs)
        end
      end
    end
  end
end
