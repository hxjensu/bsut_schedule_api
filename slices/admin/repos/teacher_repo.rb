# frozen_string_literal: true

module Admin
  module Repos
    class TeacherRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def show(id)
        aggregate.by_pk(id).one
      end

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def search_by_fio(query, limit: 50)
        query = query.to_s.strip
        escaped = query.gsub(/[\\%_]/) { |character| "\\#{character}" }
        pattern = "%#{escaped}%"
        fio_sql = "(teachers.last_name || ' ' || teachers.first_name || ' ' || COALESCE(teachers.middle_name, ''))"

        ids = teachers.dataset.naked
          .left_join(:teacher_on_kafedras, Sequel[:teacher_on_kafedras][:teacher_id] => Sequel[:teachers][:id])
          .left_join(:kafedras, Sequel[:kafedras][:id] => Sequel[:teacher_on_kafedras][:kafedra_id])
          .where(Sequel.lit(
            "#{fio_sql} % ? OR #{fio_sql} ILIKE ? OR COALESCE(kafedras.name, '') ILIKE ? OR COALESCE(kafedras.short_name, '') ILIKE ?",
            query, pattern, pattern, pattern
          ))
          .select(Sequel[:teachers][:id])
          .distinct
          .limit(limit)
          .all
          .map { |row| row[:id] }

        return [] if ids.empty?

        by_id = aggregate.where(id: ids).to_a.to_h { |teacher| [teacher.id, teacher] }
        ids.filter_map { |id| by_id[id] }
      end

      def by_faculty(faculty_id)
        ids = teachers.dataset.naked
          .join(:teacher_on_kafedras, teacher_id: :id)
          .join(:kafedras, { id: Sequel[:teacher_on_kafedras][:kafedra_id] }, table_alias: :kaf)
          .where(Sequel[:kaf][:faculty_id] => faculty_id.to_i)
          .select(Sequel[:teachers][:id])
          .distinct
          .all
          .map { |r| r[:id] }

        return [] if ids.empty?

        aggregate.where(id: ids).to_a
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

      def delete_with_dependency_check(id)
        teacher_id = Integer(id)

        transaction do
          teacher = teachers.dataset.where(id: teacher_id).for_update.first
          next({ status: :missing }) unless teacher

          dependencies = {
            memberships:      teachers.dataset.db[:teacher_on_kafedras].where(teacher_id:).count,
            time_constraints: teachers.dataset.db[:teacher_time_constraints].where(teacher_id:).count,
            room_reservations: teachers.dataset.db[:room_reservations].where(teacher_id:).count,
            schedule_wishes:  teachers.dataset.db[:teacher_schedule_wishes].where(teacher_id:).count,
            notice_exports:   teachers.dataset.db[:notice_export_files].where(teacher_id:).count,
            linked_accounts:  teachers.dataset.db[:accounts].where(teacher_id:).count
          }
          next({ status: :blocked, teacher:, dependencies: }) if dependencies.values.any?(&:positive?)

          deleted = teachers.dataset.where(id: teacher_id).delete
          deleted.positive? ? { status: :deleted, teacher: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      private

      # Read the combine graph from the presenter so the serializer's include:
      # list and the DB combine never drift apart.
      def aggregate
        teachers.combine(*paths_to_combine(Admin::Presenters::TeacherPresenter.combine_graph))
      end
    end
  end
end
