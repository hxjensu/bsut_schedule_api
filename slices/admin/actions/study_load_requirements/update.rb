# frozen_string_literal: true

module Admin
  module Actions
    module StudyLoadRequirements
      # PATCH /admin/study_load_requirements/:id
      #
      # Allows updating SLR's own scalar columns and FK links (activity_type_id, stream_id).
      # Mutating the referenced lookup records (e.g. renaming an activity_type) is outside
      # this surface — only the link (FK column) may be changed.
      #
      # Security: re-pointing stream_id to a stream owned by a different kafedra would move
      # load out of the requesting admin's scope. We detect this and reject it with 403 before
      # writing, even though the authorizer already approved the request against the *current*
      # row's kafedra.
      class Update < Admin::Action
        include Deps[
          repo:                "repos.study_load_requirement_repo",
          stream_repo:         "repos.curriculum_stream_repo",
          validation_contract: "contracts.study_load_requirements.update_contract",
          presenter:           "presenters.study_load_requirement_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)
          return if stream_relink_forbidden?(request, response)

          attributes = request.params[:study_load_requirement].dup
          if attributes[:subject_id]
            target_stream = repo.stream_for_subject(
              requirement_id: request.params[:id], subject_id: attributes[:subject_id]
            )
            unless target_stream
              response.status = 422
              response.body = { errors: { subject_id: ["subject is not available for this group"] } }.to_json
              return
            end
            attributes[:stream_id] = target_stream[:id]
          end

          record = repo.update_with_associations(
            request.params[:id],
            attributes.except(:subject_id)
          )

          unless record
            response.status = 404
            response.body = { error: "StudyLoadRequirement not found" }.to_json
            return
          end

          present(request, response, presenter, record)
        end

        private

        # Returns true (and writes a 403) when a kafedra_admin attempts to re-point stream_id
        # to a stream that belongs to a kafedra outside their scope. super_admin always passes.
        def stream_relink_forbidden?(request, response)
          new_stream_id = request.params.dig(:study_load_requirement, :stream_id)
          return false if new_stream_id.nil?
          return false if current_account.super_admin?

          target_stream = stream_repo.find_by_id(new_stream_id)

          unless target_stream
            response.status = 422
            response.body = { errors: { stream_id: ["target stream not found"] } }.to_json
            return true
          end

          unless current_account.scopes_kafedra?(target_stream[:kafedra_id])
            response.status = 403
            response.body = { error: "forbidden: target stream belongs to a kafedra outside your scope" }.to_json
            return true
          end

          false
        end
      end
    end
  end
end
