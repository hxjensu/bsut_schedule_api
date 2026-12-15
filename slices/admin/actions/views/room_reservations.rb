# frozen_string_literal: true

module Admin
  module Actions
    module Views
      class RoomReservations < Admin::Action
        include Deps[
          repo: "repos.mv_room_reservations_repo",
          validation_contract: "contracts.views.faculty_semester_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          p = request.params
          rows =
            if p[:faculty_id] && p[:semester_id]
              repo.for_faculty_and_semester(faculty_id: p[:faculty_id], semester_id: p[:semester_id])
            elsif p[:faculty_id]
              repo.for_faculty(p[:faculty_id])
            elsif p[:semester_id]
              repo.for_semester(p[:semester_id])
            else
              []
            end

          render_serialized(response, Admin::Serializers::RoomReservationsViewSerializer, rows)
        end
      end
    end
  end
end
