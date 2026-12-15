# frozen_string_literal: true

module Admin
  module Actions
    module StudyLoadRequirements
      class ReplaceAssignments < Admin::Action
        authorize_as resource: "study_load_requirements", action: :update

        include Deps[
          repo:                "repos.study_load_requirement_repo",
          assignment_repo:     "repos.teaching_assignment_repo",
          memberships:         "relations.teacher_on_kafedras",
          rooms:               "relations.rooms",
          validation_contract: "contracts.study_load_requirements.replace_assignments_contract",
          presenter:           "presenters.study_load_requirement_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          id = request.params[:id].to_i
          requirement = repo.by_pk_with_stream(id).first
          return render_json(response, { error: "StudyLoadRequirement not found" }, status: 404) unless requirement

          values = request.params[:assignment]
          teacher_ids = Array(values[:teacher_on_kafedra_ids]).map(&:to_i).uniq
          room_ids = Array(values[:room_ids]).map(&:to_i).uniq
          kafedra_id = requirement.curriculum_stream.kafedra_id.to_i

          valid_teacher_ids = memberships.where(id: teacher_ids, kafedra_id: kafedra_id).to_a.map { |row| row[:id].to_i }
          valid_room_ids = rooms.where(id: room_ids).to_a.map { |row| row[:id].to_i }
          unless valid_teacher_ids.sort == teacher_ids.sort && valid_room_ids.sort == room_ids.sort
            return render_json(response, { errors: { assignment: ["contains an unavailable teacher or room"] } }, status: 422)
          end

          assignment_repo.replace_for_requirement(
            load_requirement_id: id,
            teacher_on_kafedra_ids: teacher_ids,
            room_ids: room_ids
          )
          present(request, response, presenter, repo.fetch(id))
        rescue ArgumentError => e
          render_json(response, { errors: { assignment: [e.message] } }, status: 422)
        end
      end
    end
  end
end
