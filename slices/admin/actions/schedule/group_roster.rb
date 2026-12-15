# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      class GroupRoster < Admin::Action
        authorize_as resource: "faculties", action: :read

        include Deps[
          repo: "repos.student_group_repo",
          serializer: "serializers.studying_groups.by_semester",
          validation_contract: "contracts.schedule.group_roster_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)
          if !request.params[:faculty_id] && !request.params[:kafedra_id] && !university_reader?
            return render_json(response, { error: "forbidden" }, status: 403)
          end

          groups = repo.studying_groups_for_semester(
            semester_id: request.params[:semester_id].to_i,
            faculty_id: request.params[:faculty_id]&.to_i,
            kafedra_id: request.params[:kafedra_id]&.to_i
          )
          render_serialized(response, serializer, groups)
        end

        private

        def university_reader? = current_account.super_admin? || current_account.scheduler?
      end
    end
  end
end
