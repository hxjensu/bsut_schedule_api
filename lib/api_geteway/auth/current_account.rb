# frozen_string_literal: true

require_relative "permission_grants"
require_relative "role_set"

module APIGeteway
  module Auth
    # Immutable value object describing the authenticated principal for the duration of a
    # request. Built from verified JWT claims — never touches the database — and consumed
    # by the authorization policies.
    #
    # Roles are split into two axes:
    #   admin roles   — super_admin, faculty_admin, kafedra_admin, scheduler
    #   identity roles — teacher (self-service), student (reserved for future)
    #
    # `teacher_id`, scopes and grants are carried in the token and compared to the current
    # account record by TokenResolver before the principal is accepted.
    class CurrentAccount
      ROLES = %w[super_admin faculty_admin kafedra_admin scheduler teacher student].freeze

      attr_reader :id, :role, :roles, :faculty_ids, :kafedra_ids, :teacher_id, :must_change_password, :permission_grants

      def self.from_claims(claims)
        scopes = claims[:scopes] || {}
        new(
          id: claims[:sub],
          role: claims[:role],
          roles: claims[:roles],
          faculty_ids: scopes[:faculty_ids],
          kafedra_ids: scopes[:kafedra_ids],
          teacher_id: claims[:teacher_id],
          must_change_password: claims[:must_change_password] || false,
          permission_grants: claims[:permission_grants]
        )
      end

      def initialize(id:, role:, roles: nil, faculty_ids: [], kafedra_ids: [],
                     teacher_id: nil, must_change_password: false, permission_grants: [])
        @id = id
        @roles = APIGeteway::Auth::RoleSet.normalize(roles || [role]).freeze
        @role = @roles.first || role
        @faculty_ids = Array(faculty_ids).map(&:to_i).freeze
        @kafedra_ids = Array(kafedra_ids).map(&:to_i).freeze
        @teacher_id = teacher_id.nil? ? nil : teacher_id.to_i
        @must_change_password = must_change_password ? true : false
        @permission_grants = APIGeteway::Auth::PermissionGrants.normalize(permission_grants).map(&:freeze).freeze
        freeze
      end

      # -----------------------------------------------------------------------
      # Admin-role predicates
      # -----------------------------------------------------------------------
      def super_admin?   = roles.include?("super_admin")
      def scheduler?     = roles.include?("scheduler")
      def faculty_admin? = roles.include?("faculty_admin")
      def kafedra_admin? = roles.include?("kafedra_admin")

      # True for the three non-super admin roles (faculty/kafedra/scheduler).
      # super_admin is intentionally excluded so the authorizer can short-circuit
      # it separately before asking any scope question.
      def admin? = faculty_admin? || kafedra_admin? || scheduler?

      # -----------------------------------------------------------------------
      # Identity-role predicates (self-service, non-admin)
      # -----------------------------------------------------------------------
      def teacher? = roles.include?("teacher")
      def student? = roles.include?("student")   # reserved — no endpoints yet

      # True when the account represents a self-service (non-admin) identity.
      # These accounts have a closed-by-default read surface and can never write.
      def self_service? = (teacher? || student?) && !admin? && !super_admin?

      # -----------------------------------------------------------------------
      # Scope membership checks (used by the authorizer for write decisions)
      # -----------------------------------------------------------------------
      def scopes_faculty?(faculty_id) = faculty_ids.include?(faculty_id.to_i)
      def scopes_kafedra?(kafedra_id) = kafedra_ids.include?(kafedra_id.to_i)

      def has_permission?(permission)
        permission_grants.any? { |grant| grant[:permission] == permission.to_s }
      end

      def permission_scope?(permission, owner)
        return true if super_admin?

        permission_grants.any? do |grant|
          next false unless grant[:permission] == permission.to_s

          case grant[:scope_type]
          when "university" then true
          when "faculty" then owner.faculty? && grant[:scope_id].to_i == owner.faculty_id.to_i
          when "kafedra" then owner.kafedra? && grant[:scope_id].to_i == owner.kafedra_id.to_i
          else false
          end
        end
      end

      # Stable comparison of the authorization-bearing claims. A short-lived JWT is
      # rejected as soon as roles, scopes or grants change in the account record.
      def authorization_fingerprint
        [roles, faculty_ids.sort, kafedra_ids.sort, teacher_id, must_change_password,
         permission_grants.map { |grant| grant.values_at(:permission, :scope_type, :scope_id) }.sort]
      end
    end
  end
end
