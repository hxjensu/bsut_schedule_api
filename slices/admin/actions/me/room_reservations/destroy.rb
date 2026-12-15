# frozen_string_literal: true

module Admin
  module Actions
    module Me
      module RoomReservations
        # DELETE /admin/me/room_reservations/:id
        class Destroy < Me::Action
          authorize_as resource: "me_room_reservations", action: :delete

          include Deps[
            repo:                "repos.room_reservation_repo",
            validation_contract: "contracts.me.room_reservations_destroy_contract"
          ]

          def handle(request, response)
            valid, = validate_with(validation_contract, request.params.to_h)
            return render_error(response, "room_reservation_invalid", status: 422) unless valid

            record = repo.cancel_active_for_teacher(
              id: request.params[:id],
              teacher_id: require_teacher_identity!
            )
            return render_error(response, "room_reservation_not_found", status: 404) unless record

            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = record.to_h
            response.status = 204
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
