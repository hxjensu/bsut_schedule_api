# frozen_string_literal: true

module Admin
  module Repos
    class AuditLogRepo < Admin::DB::Repo
      commands :create

      # Called from Admin::Events::AuditListener, off the request thread — never
      # raises into the caller's rescue-free background job without a clear signal,
      # but callers are expected to rescue around dispatch (see the listener).
      def record(user_id:, action:, entity_type:, entity_id: nil, before_data: nil, after_data: nil, ip_address: nil)
        create(
          user_id:     user_id,
          action:      action,
          entity_type: entity_type,
          entity_id:   entity_id,
          before_data: before_data,
          after_data:  after_data,
          ip_address:  ip_address
        )
      end

      def fetch(id)
        audit_logs.by_pk(id).one
      end

      def filtered(entity_type: nil, entity_id: nil, user_id: nil, date_from: nil, date_to: nil, page:, per_page:)
        scope = audit_logs
        scope = scope.where(entity_type: entity_type) if entity_type
        scope = scope.where(entity_id: entity_id) if entity_id
        scope = scope.where(user_id: user_id) if user_id
        scope = scope.where { created_at >= date_from } if date_from
        scope = scope.where { created_at <= date_to } if date_to

        scope.order(Sequel.desc(:created_at)).page(page).per_page(per_page).to_a
      end
    end
  end
end
