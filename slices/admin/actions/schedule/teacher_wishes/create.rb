# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      module TeacherWishes
        class Create < Admin::Action
          authorize_as resource: "teacher_schedule_wishes", action: :create

          include Deps[
            repo: "repos.teacher_schedule_wish_repo",
            compiler: "scheduling.compile_teacher_wish",
            context: "scheduling.build_teacher_preference_context",
            validation_contract: "contracts.schedule.teacher_wishes.create_contract"
          ]

          def handle(request, response)
            valid, result = validate_with(validation_contract, request.params.to_h)
            return render_json(response, { error: "teacher_schedule_wish_invalid" }, status: 422) unless valid

            attrs = result[:teacher_schedule_wish].to_h
            preference_context = context.call(teacher_id: attrs[:teacher_id], semester_id: attrs[:semester_id])
            requirement = preference_context[:requirements].find do |row|
              row[:key].to_i == attrs[:load_requirement_id].to_i
            end
            unless requirement && requirement[:teachers].map(&:to_i).include?(attrs[:teacher_id].to_i)
              return render_json(response, { error: "teacher_schedule_wish_assignment_invalid" }, status: 422)
            end

            wish = repo.with_preference_context_lock do
              # Recheck the load owner under the same lock used to protect the
              # workload/assignment snapshot, closing the authorization race.
              authorizer.authorize!(current_account, resource: "teacher_schedule_wishes", action: :create,
                                    params: request.params.to_h)
              compiled = compiler.call(teacher_id: attrs[:teacher_id], semester_id: attrs[:semester_id],
                                       requirement_id: attrs[:load_requirement_id], text: attrs[:text])
              current_context = context.call(teacher_id: attrs[:teacher_id], semester_id: attrs[:semester_id])
              current_requirement = current_context[:requirements].find do |row|
                row[:key].to_i == attrs[:load_requirement_id].to_i
              end
              raise Scheduling::CompileTeacherWish::Failure, "WISH_CONTEXT_CHANGED" unless current_requirement &&
                current_requirement[:teachers].map(&:to_i).include?(attrs[:teacher_id].to_i) &&
                context.fingerprint(current_context, requirement_id: attrs[:load_requirement_id]) == compiled[:context_fingerprint]

              repo.create_submission(
                id: compiled[:id], teacher_id: attrs[:teacher_id], semester_id: attrs[:semester_id],
                load_requirement_id: attrs[:load_requirement_id], account_id: current_account.id,
                source_text: attrs[:text], compiled_proposals: compiled[:proposals], findings: compiled[:findings],
                compiler_version: compiled[:compiler_version], context_fingerprint: compiled[:context_fingerprint]
              )
            end
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_ENTITY_ID_KEY] = wish.id
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_AFTER_DATA_KEY] = {
              teacher_id: wish.teacher_id, semester_id: wish.semester_id,
              load_requirement_id: wish.load_requirement_id, author_role: current_account.role
            }
            render_json(response, { data: payload(wish) }, status: 201)
          rescue Admin::Authorization::Forbidden
            render_json(response, { error: "forbidden" }, status: 403)
          rescue Scheduling::CompileTeacherWish::Failure => error
            status = %w[EMPTY_WISH WISH_TOO_LONG].include?(error.code) ? 422 : 409
            render_json(response, { error: error.code }, status:)
          end

          private

          def payload(wish)
            { id: wish.id, teacher_id: wish.teacher_id, semester_id: wish.semester_id,
              load_requirement_id: wish.load_requirement_id, status: wish.status,
              proposals: wish.compiled_proposals, findings: wish.findings, revision: wish.revision,
              submitted_at: wish.submitted_at&.iso8601 }
          end
        end
      end
    end
  end
end
