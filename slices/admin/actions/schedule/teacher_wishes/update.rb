# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      module TeacherWishes
        class Update < Admin::Action
          authorize_as resource: "teacher_schedule_wishes", action: :update

          include Deps[
            repo: "repos.teacher_schedule_wish_repo",
            compiler: "scheduling.compile_teacher_wish",
            context: "scheduling.build_teacher_preference_context",
            validation_contract: "contracts.schedule.teacher_wishes.update_contract"
          ]

          def handle(request, response)
            return unless validate_or_render(validation_contract, request.params.to_h, response)

            wish = repo.fetch(request.params[:id])
            return render_json(response, { error: "teacher_schedule_wish_not_found" }, status: 404) unless wish

            attrs = request.params[:teacher_schedule_wish]
            compiled = if attrs[:decision].to_s == "approved"
              compiler.call(teacher_id: wish.teacher_id, semester_id: wish.semester_id,
                            text: wish.source_text, wish_id: wish.id, requirement_id: wish.load_requirement_id)
            end
            result = repo.with_preference_context_lock do
              current = repo.fetch(request.params[:id])
              next :not_found unless current
              next :changed unless current.revision.to_i == attrs[:revision].to_i

              if attrs[:decision].to_s == "approved"
                current_fingerprint = context.fingerprint(context.call(
                  teacher_id: current.teacher_id, semester_id: current.semester_id
                ), requirement_id: current.load_requirement_id)
                unless current_fingerprint == compiled[:context_fingerprint]
                  if current.status.to_s == "approved" && current.context_fingerprint.to_s != current_fingerprint
                    findings = canonical(current.findings || []) + [{
                      "code" => "STALE_APPROVED_CONTEXT", "severity" => "review",
                      "sources" => [current.id.to_s],
                      "message" => "Профиль, нагрузка или версия разбора текста изменились после одобрения. Пожелание нужно проверить заново; до повторного одобрения оно не учитывается при составлении."
                    }]
                    repo.invalidate_approved_context(
                      id: current.id, expected_fingerprint: current.context_fingerprint,
                      expected_compiler_version: current.compiler_version, findings:
                    )
                  end
                  next :context_changed
                end

                unless same_compilation?(current, compiled)
                  refreshed = repo.refresh_compilation(
                    id: current.id, compiled_proposals: compiled[:proposals], findings: compiled[:findings],
                    compiler_version: compiled[:compiler_version], context_fingerprint: compiled[:context_fingerprint],
                    expected_revision: attrs[:revision]
                  )
                  next refreshed ? :recompiled : :changed
                end
                next :needs_resolution unless approvable?(current)

                conflicts = repo.contradictory_preferences(
                  teacher_id: current.teacher_id, semester_id: current.semester_id,
                  proposals: current.compiled_proposals || [], except_id: current.id
                )
                next :contradiction unless conflicts[:proposal_indexes].empty?
              end

              changed = repo.review(id: current.id, decision: attrs[:decision], account_id: current_account.id,
                                    expected_revision: attrs[:revision])
              changed ? [:updated, current] : :changed
            end
            return render_json(response, { error: "teacher_schedule_wish_not_found" }, status: 404) if result == :not_found
            return render_json(response, { error: "teacher_schedule_wish_changed" }, status: 409) if result == :changed
            return render_json(response, { error: "teacher_schedule_wish_recompiled" }, status: 409) if result == :recompiled
            return render_json(response, { error: "teacher_schedule_wish_context_changed" }, status: 409) if result == :context_changed
            return render_json(response, { error: "teacher_schedule_wish_needs_resolution" }, status: 422) if result == :needs_resolution
            return render_json(response, { error: "teacher_schedule_wish_contradiction" }, status: 409) if result == :contradiction

            _status, current = result

            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_ENTITY_ID_KEY] = current.id
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_AFTER_DATA_KEY] = {
              decision: attrs[:decision].to_s, revision: attrs[:revision].to_i + 1
            }
            render_json(response, { data: { id: current.id, status: attrs[:decision].to_s,
                                            revision: attrs[:revision].to_i + 1 } })
          rescue Scheduling::CompileTeacherWish::Failure
            render_json(response, { error: "teacher_schedule_wish_compiler_unavailable" }, status: 503)
          end

          private

          def approvable?(wish)
            proposals = wish.compiled_proposals || []
            findings = wish.findings || []
            codes = findings.map { |finding| finding["code"] || finding[:code] }
            proposals.any? && (codes - ["PROFILE_TEXT_CONTRADICTION"]).empty?
          end

          def same_compilation?(wish, compiled)
            canonical(wish.compiled_proposals || []) == canonical(compiled[:proposals]) &&
              canonical(wish.findings || []) == canonical(compiled[:findings]) &&
              wish.compiler_version.to_s == compiled[:compiler_version].to_s &&
              wish.context_fingerprint.to_s == compiled[:context_fingerprint].to_s
          end

          def canonical(value)
            case value
            when Hash then value.to_h { |key, child| [key.to_s, canonical(child)] }.sort.to_h
            when Array then value.map { |child| canonical(child) }
            else value
            end
          end
        end
      end
    end
  end
end
