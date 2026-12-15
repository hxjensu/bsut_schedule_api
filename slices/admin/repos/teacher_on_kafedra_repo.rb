# frozen_string_literal: true

module Admin
  module Repos
    class TeacherOnKafedraRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def find_with_kafedras(kafedra_id)
        aggregate.where(kafedra_id: kafedra_id).to_a
      end

      def by_kafedra(kafedra_id, limit: 100)
        aggregate.where(kafedra_id: kafedra_id.to_i).limit(limit).to_a
      end

      # Returns all kafedra memberships for a specific teacher (used by /admin/me/kafedras).
      def by_teacher(teacher_id)
        aggregate.where(teacher_id: teacher_id.to_i).to_a
      end

      def find_membership(teacher_id:, kafedra_id:)
        teacher_on_kafedras.where(teacher_id: teacher_id.to_i, kafedra_id: kafedra_id.to_i).one
      end

      private

      def aggregate
        teacher_on_kafedras.combine(:teacher, :kafedra)
      end
    end
  end
end
