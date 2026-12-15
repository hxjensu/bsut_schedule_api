# frozen_string_literal: true

require "json"

module Admin
  module Actions
    module Schedule
      class GenerationRunsCreate < Admin::Action
          authorize_as resource: "schedule_generation_runs", action: :create

          include Deps[
            jobs: "repos.schedule_generation_run_repo",
            validation_contract: "contracts.schedule.generation_runs.create_contract"
          ]

          def handle(request, response)
            return unless validate_or_render(validation_contract, request.params.to_h, response)

            attrs = request.params[:schedule_generation_run]
            run = jobs.enqueue(
              scope_type: attrs[:scope_type], faculty_id: attrs[:faculty_id], semester_id: attrs[:semester_id],
              requested_by_account_id: current_account.id
            )
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_ENTITY_ID_KEY] = run.id
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_AFTER_DATA_KEY] = {
              scope_type: run.scope_type, faculty_id: run.faculty_id, semester_id: run.semester_id,
              status: run.status, source_digest: run.source_digest
            }
            response.headers["Location"] = "/admin/schedule/generation_runs/#{run.id}"
            render_json(response, { data: { id: run.id, status: run.status,
                                           status_url: "/admin/schedule/generation_runs/#{run.id}" } }, status: 202)
          end

      end
    end
  end
end
