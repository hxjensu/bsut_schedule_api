# frozen_string_literal: true

module Admin
  module Actions
    module Me
      module ScheduleWishes
        class Create < Me::Action
          authorize_as resource: "me_schedule_wishes", action: :create

          include Deps[
            compiler: "scheduling.compile_teacher_wish",
            context: "scheduling.build_teacher_preference_context",
            repo: "repos.teacher_schedule_wish_repo",
            validation_contract: "contracts.me.schedule_wishes.create_contract"
          ]

          def handle(request, response)
            valid, result = validate_with(validation_contract, request.params.to_h)
            return render_json(response, { error: "schedule_wish_invalid" }, status: 422) unless valid

            teacher_id = require_teacher_identity!
            attrs = result[:schedule_wish].to_h
            ids = attrs[:load_requirement_ids]
            wishes = repo.with_preference_context_lock do
              repo.transaction(savepoint: true) do
                current = context.call(teacher_id:, semester_id: attrs[:semester_id])
                raise Scheduling::CompileTeacherWish::Failure, "WISH_ASSIGNMENT_INVALID" if current[:requirements].empty?
                if ids && ids.any? { |id| current[:requirements].none? { |row| row[:key].to_i == id && row[:teachers].map(&:to_i).include?(teacher_id.to_i) } }
                  raise Scheduling::CompileTeacherWish::Failure, "WISH_ASSIGNMENT_INVALID"
                end
                Array(ids || [nil]).map do |requirement_id|
                  compiled = compiler.call(teacher_id:, semester_id: attrs[:semester_id], requirement_id:, text: attrs[:text])
                  latest = context.call(teacher_id:, semester_id: attrs[:semester_id])
                  raise Scheduling::CompileTeacherWish::Failure, "WISH_CONTEXT_CHANGED" unless context.fingerprint(latest, requirement_id:) == compiled[:context_fingerprint]

                  repo.create_submission(
                    id: compiled[:id], teacher_id:, semester_id: attrs[:semester_id], account_id: current_account.id,
                    load_requirement_id: requirement_id, source_text: attrs[:text], compiled_proposals: compiled[:proposals], findings: compiled[:findings],
                    compiler_version: compiled[:compiler_version], context_fingerprint: compiled[:context_fingerprint]
                  )
                end
              end
            end
            render_json(response, { data: ids ? wishes.map { |wish| payload(wish) } : payload(wishes.first) }, status: 201)
          rescue Scheduling::CompileTeacherWish::Failure => error
            status = %w[EMPTY_WISH WISH_TOO_LONG WISH_ASSIGNMENT_INVALID].include?(error.code) ? 422 : error.code == "WISH_CONTEXT_CHANGED" ? 409 : 503
            render_json(response, { error: error.code }, status:)
          end

          private

          def payload(wish)
            { id: wish.id, semester_id: wish.semester_id, load_requirement_id: wish.load_requirement_id, status: wish.status,
              proposals: wish.compiled_proposals, findings: wish.findings, revision: wish.revision,
              submitted_at: wish.submitted_at&.iso8601 }
          end
        end
      end
    end
  end
end
