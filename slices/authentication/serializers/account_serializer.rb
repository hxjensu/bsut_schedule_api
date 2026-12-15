# frozen_string_literal: true

module Authentication
  module Serializers
    class AccountSerializer < Authentication::Serializer
      set_type :account

      attributes :email, :role, :roles, :status, :teacher_id

      attribute :teacher_name do |account, params|
        params.fetch(:teacher_names, {})[account.teacher_id]
      end

      # Projected the same way Account#public_attributes always has —
      # never expose password_digest.
      attribute :scopes do |account, params|
        account.scopes.map do |scope|
          {
            faculty_id: scope.faculty_id,
            faculty_name: params.fetch(:faculty_names, {})[scope.faculty_id],
            kafedra_id: scope.kafedra_id,
            kafedra_name: params.fetch(:kafedra_names, {})[scope.kafedra_id]
          }
        end
      end

      attribute :permission_grants do |account, params|
        account.permission_grants.map do |grant|
          {
            permission: grant[:permission],
            scope_type: grant[:scope_type],
            scope_id: grant[:scope_id],
            scope_name: case grant[:scope_type]
                        when "faculty" then params.fetch(:grant_faculty_names, {})[grant[:scope_id]]
                        when "kafedra" then params.fetch(:grant_kafedra_names, {})[grant[:scope_id]]
                        else "Университет"
                        end
          }
        end
      end

      # Surfaced only once, immediately after admin-provisioning when no password was
      # supplied — never persisted on the account, never returned by any other endpoint.
      # Passed in via serializer `params:`, not a real attribute of the resource.
      attribute :initial_password, if: proc { |_account, params| params[:initial_password] } do |_account, params|
        params[:initial_password]
      end
    end
  end
end
