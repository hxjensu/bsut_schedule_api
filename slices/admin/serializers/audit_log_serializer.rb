# frozen_string_literal: true

module Admin
  module Serializers
    class AuditLogSerializer < Admin::Serializer
      set_type :audit_log

      attributes :user_id, :action, :entity_type, :entity_id,
                 :before_data, :after_data, :ip_address, :created_at
    end
  end
end
