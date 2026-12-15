# frozen_string_literal: true

module Admin
  module Services
    # A notice contains the teacher's full date-resolved workload. For scoped
    # administrators, require every department represented by that teacher to be
    # in scope; membership in one department must not reveal another's schedule.
    class NoticeExportAccess < APIGeteway::Service
      include Deps[source: "repos.notice_export_source_repo"]

      def allowed_for_teacher?(account:, teacher_id:)
        return true if global?(account)

        kafedra_ids = source.kafedra_ids_for_teacher(teacher_id)
        return false if kafedra_ids.empty?

        kafedra_ids.all? { |id| allowed_for_kafedra?(account: account, kafedra_id: id) }
      end

      def allowed_for_batch?(account:, kafedra_id:, teacher_ids:)
        allowed_for_kafedra?(account: account, kafedra_id: kafedra_id) &&
          Array(teacher_ids).all? { |teacher_id| allowed_for_teacher?(account: account, teacher_id: teacher_id) }
      end

      private

      def global?(account)
        account.super_admin? || account.scheduler?
      end

      def allowed_for_kafedra?(account:, kafedra_id:)
        return true if global?(account)
        return account.scopes_kafedra?(kafedra_id) if account.kafedra_admin?
        return false unless account.faculty_admin?

        faculty_id = source.faculty_id_for_kafedra(kafedra_id)
        faculty_id && account.scopes_faculty?(faculty_id)
      end
    end
  end
end
