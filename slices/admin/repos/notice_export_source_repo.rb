# frozen_string_literal: true

module Admin
  module Repos
    # Source lookup only. The actual timetable content remains exclusively in
    # TeacherNotice / ScheduleOccurrences; this repository never builds notices.
    class NoticeExportSourceRepo < Admin::DB::Repo
      def teacher?(id)
        teachers.where(id: id.to_i).exist?
      end

      def semester?(id)
        semesters.where(id: id.to_i).exist?
      end

      def kafedra?(id)
        kafedras.where(id: id.to_i).exist?
      end

      def teacher_ids_for_kafedra(kafedra_id)
        teacher_on_kafedras.dataset.where(kafedra_id: kafedra_id.to_i).select_map(:teacher_id).map(&:to_i).uniq.sort
      end

      def kafedra_ids_for_teacher(teacher_id)
        teacher_on_kafedras.dataset.where(teacher_id: teacher_id.to_i).select_map(:kafedra_id).map(&:to_i).uniq.sort
      end

      def faculty_id_for_kafedra(kafedra_id)
        kafedras.dataset.where(id: kafedra_id.to_i).select_map(:faculty_id).first&.to_i
      end
    end
  end
end
