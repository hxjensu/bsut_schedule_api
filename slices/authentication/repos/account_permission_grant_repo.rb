# frozen_string_literal: true

module Authentication
  module Repos
    class AccountPermissionGrantRepo < Authentication::DB::Repo
      commands :create, delete: :by_pk

      def for_account(account_id)
        account_permission_grants.where(account_id:).order(:permission, :scope_type, :scope_id).to_a
      end

      def replace_for_account(account_id, grants)
        account_permission_grants.where(account_id:).command(:delete).call
        Array(grants).each do |grant|
          account_permission_grants.command(:create).call(
            account_id:, permission: grant[:permission], scope_type: grant[:scope_type], scope_id: grant[:scope_id]
          )
        end
      end

      def valid_scope_references?(grants)
        grants = APIGeteway::Auth::PermissionGrants.normalize(grants)
        faculty_ids = grants.select { |grant| grant[:scope_type] == "faculty" }.map { |grant| grant[:scope_id] }.uniq
        kafedra_ids = grants.select { |grant| grant[:scope_type] == "kafedra" }.map { |grant| grant[:scope_id] }.uniq
        faculty_ids.sort == Admin::Slice["relations.faculties"].where(id: faculty_ids).to_a.map { |row| row[:id].to_i }.sort &&
          kafedra_ids.sort == Admin::Slice["relations.kafedras"].where(id: kafedra_ids).to_a.map { |row| row[:id].to_i }.sort
      end
    end
  end
end
