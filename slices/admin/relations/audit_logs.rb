# frozen_string_literal: true

module Admin
  module Relations
    class AuditLogs < Admin::DB::Relation
      schema :audit_logs, infer: true
    end
  end
end
