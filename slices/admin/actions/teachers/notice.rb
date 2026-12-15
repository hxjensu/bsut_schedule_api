# frozen_string_literal: true

module Admin
  module Actions
    module Teachers
      # GET /admin/teachers/:teacher_id/notice?semester_id=&period=
      #
      # The teacher notice report ("Извещение"): every class this teacher must
      # actually teach within one calendar period (semester / lecture_week /
      # credit_week / exam_session) of one semester, across however many student
      # groups they are assigned to. A class taught jointly to several groups (a
      # "stream") is merged into a single row — see
      # APIGeteway::Queries::TeacherNotice. Read-only.
      class Notice < Admin::Action
        authorize_as resource: "teachers", action: :read

        include Deps[
          repo:                "repos.teacher_notice_repo",
          serializer:          "serializers.teachers.notice",
          validation_contract: "contracts.teachers.notice_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          report = repo.call(
            teacher_id:  request.params[:teacher_id].to_i,
            semester_id: request.params[:semester_id].to_i,
            period_kind: request.params[:period].to_s
          )
          return render_json(response, { error: "Teacher not found" }, status: 404) unless report.teacher
          return render_json(response, { error: "Semester not found" }, status: 404) unless report.semester_number

          render_serialized(response, serializer, report)
        end
      end
    end
  end
end
