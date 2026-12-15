# frozen_string_literal: true

module Admin
  module Presenters
    class AuditLogPresenter < Admin::Presenter
      serializer Admin::Serializers::AuditLogSerializer

      link(:self) { |log, ctx| ctx.url("/admin/audit_logs/#{log.id}") }
    end
  end
end
