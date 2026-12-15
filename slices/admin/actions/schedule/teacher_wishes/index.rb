# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      module TeacherWishes
        class Index < Admin::Action
          authorize_as resource: "teacher_schedule_wishes", action: :read

          include Deps[
            repo: "repos.teacher_schedule_wish_repo",
            teachers: "relations.teachers",
            validation_contract: "contracts.schedule.teacher_wishes.index_contract"
          ]

          def handle(request, response)
            valid, = validate_with(validation_contract, request.params.to_h)
            return render_json(response, { error: "teacher_schedule_wish_query_invalid" }, status: 422) unless valid

            semester_id = request.params[:semester_id].to_i
            rows = repo.for_semester(semester_id:)
            teacher_ids = rows.map(&:teacher_id).uniq
            teacher_names = teachers.where(id: teacher_ids).to_a.to_h do |teacher|
              id = field(teacher, :id)
              name = %i[last_name first_name middle_name].filter_map { |key| field(teacher, key) }
                .reject(&:empty?).join(" ")
              [id, name]
            end
            account_roles = repo.account_roles(account_ids: rows.map(&:submitted_by_account_id))
            requirement_labels = repo.requirement_labels(load_requirement_ids: rows.map(&:load_requirement_id))
            wishes = rows.map do |wish|
              role = account_roles[wish.submitted_by_account_id.to_s]
              payload(wish, teacher_names[wish.teacher_id], role,
                      requirement_labels[wish.load_requirement_id.to_i])
            end
            render_json(response, { data: wishes })
          end

        private

        def field(record, key)
          return record.public_send(key) if record.respond_to?(key)

          record[key] || record[key.to_s]
        end

        def payload(wish, teacher_name, author_role, requirement_label)
            proposals = wish.compiled_proposals || []
            findings = wish.findings || []
            actionable_findings = findings.map { |finding| finding["code"] || finding[:code] } -
              %w[PROFILE_TEXT_CONTRADICTION STALE_APPROVED_CONTEXT]
            { id: wish.id, teacher_id: wish.teacher_id, teacher_name: teacher_name.to_s, semester_id: wish.semester_id,
              load_requirement_id: wish.load_requirement_id,
              load_requirement_label: requirement_label,
              author_role:, text: wish.source_text, status: wish.status, proposals:, findings:,
              revision: wish.revision, compiler_version: wish.compiler_version,
              can_approve: proposals.any? && actionable_findings.empty?,
              submitted_at: wish.submitted_at&.iso8601, reviewed_at: wish.reviewed_at&.iso8601 }
          end
        end
      end
    end
  end
end
