# frozen_string_literal: true

module APIGeteway
  module Auth
    module PermissionGrants
      CATALOG = "references.manage"
      PUBLISH = "schedule.publish"
      PERMISSIONS = [CATALOG, PUBLISH].freeze
      SCOPES = %w[university faculty kafedra].freeze

      module_function

      def normalize(grants)
        Array(grants).map do |grant|
          value = grant.respond_to?(:to_h) ? grant.to_h : {}
          value = value.transform_keys(&:to_sym)
          {
            permission: value[:permission].to_s,
            scope_type: value[:scope_type].to_s,
            scope_id: value[:scope_id].to_i
          }
        end.uniq { |grant| grant.values_at(:permission, :scope_type, :scope_id) }
          .sort_by { |grant| [grant[:permission], grant[:scope_type], grant[:scope_id]] }
      end

      def valid?(grants)
        return false unless grants.is_a?(Array) && grants.length <= 100

        normalized = normalize(grants)
        return false unless normalized.length == grants.length

        normalized.all? do |grant|
          permission = grant[:permission]
          scope_type = grant[:scope_type]
          scope_id = grant[:scope_id]
          PERMISSIONS.include?(permission) && SCOPES.include?(scope_type) &&
            if permission == CATALOG
              scope_type == "university" && scope_id.zero?
            else
              (scope_type == "university" && scope_id.zero?) ||
                (%w[faculty kafedra].include?(scope_type) && scope_id.positive?)
            end
        end
      rescue TypeError, ArgumentError
        false
      end

      def effective(attrs, current = nil)
        grants = if attrs.key?(:permission_grants)
                   attrs[:permission_grants]
                 else
                   current&.permission_grants || []
                 end
        normalize(grants)
      end
    end
  end
end
