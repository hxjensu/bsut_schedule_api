# frozen_string_literal: true

module Portal
  module Repos
    class TeacherRepo < Portal::DB::Repo
      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def search_by_fio(query)
        scheduled.search_by_fio(query).combine(:post, :academic_degree, :academic_title).to_a
      end

      def by_kafedra(kafedra_id)
        ids = teachers.dataset.naked
          .join(:teacher_on_kafedras, teacher_id: :id)
          .where(Sequel[:teacher_on_kafedras][:kafedra_id] => kafedra_id.to_i)
          .select(Sequel[:teachers][:id])
          .distinct
          .all
          .map { |r| r[:id] }

        return [] if ids.empty?

        aggregate.where(id: ids).to_a
      end

      private

      def scheduled
        teachers.where(id: schedule_presence.teacher_ids)
      end

      def aggregate
        scheduled.combine(:post, :academic_degree, :academic_title)
      end
    end
  end
end
