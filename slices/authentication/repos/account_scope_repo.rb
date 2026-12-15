# frozen_string_literal: true

module Authentication
  module Repos
    class AccountScopeRepo < Authentication::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def for_account(account_id)
        account_scopes.where(account_id: account_id).to_a
      end

      def delete_for_account(account_id)
        account_scopes.where(account_id: account_id).command(:delete).call
      end

      def valid_scope_references?(scopes)
        scopes = Array(scopes)
        faculty_ids = scopes.filter_map { |scope| value(scope, :faculty_id)&.to_i }.select(&:positive?).uniq
        kafedra_ids = scopes.filter_map { |scope| value(scope, :kafedra_id)&.to_i }.select(&:positive?).uniq
        faculty_ids.sort == Admin::Slice["relations.faculties"].where(id: faculty_ids).to_a.map { |row| row[:id].to_i }.sort &&
          kafedra_ids.sort == Admin::Slice["relations.kafedras"].where(id: kafedra_ids).to_a.map { |row| row[:id].to_i }.sort
      end

      private

      def value(row, key)
        row.respond_to?(key) ? row.public_send(key) : row[key] || row[key.to_s]
      end
    end
  end
end
