# frozen_string_literal: true

module Admin
  module Actions
    module Me
      module RoomReservations
        # GET /admin/me/room_reservations
        class Index < Me::Action
          authorize_as resource: "me_room_reservations", action: :read

          include Deps[
            repo:                "repos.room_reservation_repo",
            validation_contract: "contracts.me.room_reservations_index_contract",
            serializer:          "serializers.me.room_reservations"
          ]

          def handle(request, response)
            valid, = validate_with(validation_contract, request.params.to_h)
            return render_error(response, "room_reservation_query_invalid", status: 422) unless valid

            teacher_id = require_teacher_identity!
            params = request.params
            reservations = repo.active_for_teacher(
              teacher_id: teacher_id,
              date_from:  params[:date_from],
              date_to:    params[:date_to],
              page:       (params[:page] || 1).to_i,
              per_page:   (params[:per_page] || 50).to_i
            )

            render_serialized(response, serializer, reservations)
          end

          private

          def render_error(response, code, status:)
            render_json(response, { error: code }, status: status)
          end
        end
      end
    end
  end
end
