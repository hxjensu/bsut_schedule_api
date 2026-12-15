# frozen_string_literal: true

module Admin
  module Actions
    module Me
      module ScheduleWishes
        class Index < Me::Action
          authorize_as resource: "me_schedule_wishes", action: :read

          include Deps[
            repo: "repos.teacher_schedule_wish_repo",
            validation_contract: "contracts.me.schedule_wishes.index_contract"
          ]

          def handle(request, response)
            valid, = validate_with(validation_contract, request.params.to_h)
            return render_json(response, { error: "schedule_wish_query_invalid" }, status: 422) unless valid

            wishes = repo.for_teacher(teacher_id: require_teacher_identity!, semester_id: request.params[:semester_id])
            labels = repo.requirement_labels_with_groups(load_requirement_ids: wishes.map(&:load_requirement_id))
            render_json(response, { data: wishes.map { |wish| payload(wish).merge(requirement_label: labels[wish.load_requirement_id.to_i]) } })
          end

          private

          def payload(wish)
            { id: wish.id, semester_id: wish.semester_id, load_requirement_id: wish.load_requirement_id, text: wish.source_text, status: wish.status,
              proposals: wish.compiled_proposals, findings: wish.findings,
              compiler_version: wish.compiler_version, revision: wish.revision,
              submitted_at: wish.submitted_at&.iso8601, reviewed_at: wish.reviewed_at&.iso8601 }
          end
        end
      end
    end
  end
end
