# frozen_string_literal: true

module Admin
  module Teachers
    # Enforces field-level write restrictions on teacher attributes per role.
    #   super_admin / faculty_admin → all fields
    #   kafedra_admin → academic-metadata subset only (cannot rename a teacher)
    class FieldPolicy
      include Dry::Monads[:result]

      KAFEDRA_ADMIN_FIELDS = %w[post_id academic_degree_id academic_title_id sovmestitel].freeze
      ALL_FIELDS = (KAFEDRA_ADMIN_FIELDS + %w[first_name middle_name last_name]).freeze

      def call(account:, params:)
        return Success(params) if account.super_admin? || account.faculty_admin?
        return Success(params) unless account.kafedra_admin?

        incoming = params.transform_keys(&:to_s)
        rejected = incoming.keys - KAFEDRA_ADMIN_FIELDS
        return Failure([:forbidden_fields, rejected]) if rejected.any?

        Success(incoming.slice(*KAFEDRA_ADMIN_FIELDS).transform_keys(&:to_sym))
      end
    end
  end
end
