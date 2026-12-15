# frozen_string_literal: true

module Authentication
  module Contracts
    module Accounts
      class CreateContract < Dry::Validation::Contract
        ROLES = APIGeteway::Auth::RoleSet::ORDER

        params do
          required(:account).hash do
            required(:email).filled(:string, format?: /@/)
            optional(:password).filled(:string, min_size?: 8)
            optional(:role).filled(:string, included_in?: ROLES)
            optional(:roles).array(:string)
            optional(:teacher_id).maybe(:integer, gt?: 0)
            optional(:scopes).array(:hash) do
              optional(:faculty_id).maybe(:integer)
              optional(:kafedra_id).maybe(:integer)
            end
            optional(:permission_grants).array(:hash) do
              required(:permission).filled(:string)
              required(:scope_type).filled(:string)
              required(:scope_id).filled(:integer, gteq?: 0)
            end
          end
        end

        rule(:account) do
          roles = APIGeteway::Auth::RoleSet.effective(value)
          key(:roles).failure("select at least one distinct valid role") unless APIGeteway::Auth::RoleSet.valid?(roles)
          key(:role).failure("must match the primary role") if value[:role] && value[:roles] && value[:role] != roles.first
          unless APIGeteway::Auth::RoleSet.valid_state?(roles:, teacher_id: value[:teacher_id], scopes: value[:scopes])
            key.failure("roles, teacher and scopes are inconsistent")
          end
          grants = value.fetch(:permission_grants, [])
          key(:permission_grants).failure("permission grants are invalid") unless APIGeteway::Auth::PermissionGrants.valid?(grants)
        end

        rule("account.password") do
          next unless key?
          key.failure(PasswordPolicy::FAILURE_MESSAGE) if PasswordPolicy.weak?(value)
        end
      end
    end
  end
end
