# frozen_string_literal: true

module Admin
  module Actions
    module Me
      module RoomReservations
        # POST /admin/me/room_reservations
        class Create < Me::Action
          authorize_as resource: "me_room_reservations", action: :create

          include Deps[
            repo:                "repos.room_reservation_repo",
            room_repo:           "repos.room_repo",
            time_slot_repo:      "repos.time_slot_repo",
            validation_contract: "contracts.me.room_reservations_create_contract",
            serializer:          "serializers.me.room_reservations"
          ]

          def handle(request, response)
            valid, result = validate_with(validation_contract, request.params.to_h)
            return render_error(response, "room_reservation_invalid", status: 422) unless valid

            teacher_id = require_teacher_identity!
            attrs = result[:room_reservation].to_h

            return render_error(response, "room_not_found", status: 404) unless room_repo.fetch(attrs[:room_id])
            return render_error(response, "time_slot_not_found", status: 404) unless time_slot_repo.fetch(attrs[:time_slot_id])

            record = repo.with_placement_lock do
              if repo.conflicts?(room_id: attrs[:room_id], time_slot_id: attrs[:time_slot_id], reserved_date: attrs[:reserved_date])
                next nil
              end

              repo.create_with_associations(attrs.merge(teacher_id: teacher_id, created_by_id: current_account.id))
            end
            return render_error(response, "room_reservation_conflict", status: 409) unless record

            record_audit_snapshot(record)
            render_serialized(response, serializer, record, status: 201)
          rescue Sequel::UniqueConstraintViolation
            render_error(response, "room_reservation_conflict", status: 409)
          rescue Sequel::ForeignKeyConstraintViolation
            # A room or time slot may be removed after the existence check. Do not
            # disclose driver details to the Russian UI.
            render_error(response, "room_reservation_invalid_reference", status: 422)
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
