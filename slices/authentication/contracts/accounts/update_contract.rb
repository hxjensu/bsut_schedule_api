# frozen_string_literal: true

module Authentication
  module Contracts
    module Accounts
      class UpdateContract < Dry::Validation::Contract
        ROLES = %w[super_admin faculty_admin kafedra_admin scheduler teacher student].freeze

        params do
          required(:account).hash do
            optional(:email).filled(:string, format?: /@/)
            optional(:status).filled(:string, included_in?: %w[active disabled])
            optional(:password).filled(:string, min_size?: 8)
            optional(:generate_password).filled(:bool)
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
          if value.empty?
            key.failure("must provide at least one field to update")
          end
          key.failure("password and generate_password cannot be used together") if value[:password] && value[:generate_password]
          if value.key?(:roles)
            roles = APIGeteway::Auth::RoleSet.effective(value)
            key(:roles).failure("select at least one distinct valid role") unless APIGeteway::Auth::RoleSet.valid?(roles)
            key(:role).failure("must match the primary role") if value[:role] && value[:role] != roles.first
          end

          (value[:scopes] || []).each do |scope|
            present = [scope[:faculty_id], scope[:kafedra_id]].compact
            key.failure("each scope must set exactly one of faculty_id or kafedra_id") if present.size != 1
          end
          if value.key?(:permission_grants) &&
             !APIGeteway::Auth::PermissionGrants.valid?(value[:permission_grants])
            key(:permission_grants).failure("permission grants are invalid")
          end
        end

        rule("account.password") do
          next unless key?
          key.failure(PasswordPolicy::FAILURE_MESSAGE) if PasswordPolicy.weak?(value)
        end
      end
    end
  end
end
