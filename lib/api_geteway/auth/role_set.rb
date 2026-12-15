# frozen_string_literal: true

module APIGeteway
  module Auth
    module RoleSet
      ORDER = %w[super_admin faculty_admin kafedra_admin scheduler teacher student].freeze

      module_function

      def valid?(roles)
        roles.is_a?(Array) && roles.any? && roles.length <= ORDER.length &&
          roles.all? { |role| ORDER.include?(role.to_s) } && roles.map(&:to_s).uniq.length == roles.length
      end

      def normalize(roles)
        Array(roles).map(&:to_s).sort_by { |role| ORDER.index(role) || ORDER.length }
      end

      def effective(attrs, current = nil)
        roles = if attrs.key?(:roles)
                  attrs[:roles]
                elsif attrs.key?(:role)
                  [attrs[:role]]
                else
                  current&.roles || [current&.role].compact
                end
        normalize(roles)
      end

      def valid_state?(roles:, teacher_id:, scopes:)
        return false unless valid?(roles)

        scopes = Array(scopes)
        faculty = scopes.count { |scope| value(scope, :faculty_id).to_i.positive? }
        kafedra = scopes.count { |scope| value(scope, :kafedra_id).to_i.positive? }
        return false if scopes.any? { |scope| [value(scope, :faculty_id), value(scope, :kafedra_id)].count { |id| id.to_i.positive? } != 1 }
        return false if roles.include?("teacher") && !teacher_id.to_i.positive?
        return false if roles.include?("faculty_admin") && faculty.zero?
        return false if roles.include?("kafedra_admin") && kafedra.zero?
        return false if faculty.positive? && !roles.include?("faculty_admin")
        return false if kafedra.positive? && !roles.include?("kafedra_admin")

        true
      end

      def value(scope, key)
        scope[key] || scope[key.to_s]
      end
      private_class_method :value
    end
  end
end
