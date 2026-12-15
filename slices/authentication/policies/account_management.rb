# frozen_string_literal: true

module Authentication
  module Policies
    class AccountManagement
      def initialize(memberships: Admin::Slice["relations.teacher_on_kafedras"], kafedras: Admin::Slice["relations.kafedras"])
        @memberships = memberships
        @kafedras = kafedras
      end

      def may_manage_teacher?(actor, teacher_id)
        return true if actor&.super_admin?
        return false unless teacher_id.to_i.positive?

        teacher_kafedra_ids = @memberships.where(teacher_id: teacher_id.to_i).to_a.map { |row| row[:kafedra_id].to_i }
        (actor&.kafedra_admin? && (teacher_kafedra_ids & actor.kafedra_ids).any?) ||
          (actor&.faculty_admin? && faculty_kafedra_ids(actor.faculty_ids).intersect?(teacher_kafedra_ids))
      end

      def may_manage_account?(actor, account)
        return true if actor&.super_admin?
        return false unless account
        return may_manage_teacher?(actor, account.teacher_id) if account.roles == ["teacher"]
        return false unless actor&.faculty_admin? && account.roles == ["kafedra_admin"]

        scoped_ids = account.scopes.map { |scope| scope.kafedra_id.to_i }.select(&:positive?)
        scoped_ids.any? && scoped_ids.all? { |id| faculty_kafedra_ids(actor.faculty_ids).include?(id) }
      end

      def may_create?(actor, role: nil, roles: nil, teacher_id:, scopes:)
        return true if actor&.super_admin?
        selected = APIGeteway::Auth::RoleSet.normalize(roles || [role])
        return may_manage_teacher?(actor, teacher_id) if selected == ["teacher"]
        return false unless actor&.faculty_admin? && selected == ["kafedra_admin"]

        scoped_ids = Array(scopes).map { |scope| (scope[:kafedra_id] || scope["kafedra_id"]).to_i }.select(&:positive?)
        scoped_ids.any? && scoped_ids.all? { |id| faculty_kafedra_ids(actor.faculty_ids).include?(id) }
      end

      private

      def faculty_kafedra_ids(faculty_ids)
        @kafedras.where(faculty_id: Array(faculty_ids).map(&:to_i)).to_a.map { |row| row[:id].to_i }
      end
    end
  end
end
