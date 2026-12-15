# frozen_string_literal: true

module Admin
  module Actions
    module EventTransfers
      # DELETE /admin/event_transfers/:id — reverts to the original occurrence.
      class Destroy < Admin::Action
        include Deps[
          repo:                "repos.event_transfer_repo",
          event_repo:          "repos.schedule_event_repo",
          notify:              "scheduling.notify_schedule_changed",
          validation_contract: "contracts.event_transfers.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          deleted = nil
          event_repo.with_placement_lock do
            deleted = repo.revert(request.params[:id])
            enqueue_change(event_repo.load_one_for_update(deleted[:schedule_event_id]), :transfer_reverted) if deleted
          end

          unless deleted
            response.status = 404
            response.body   = { error: "event transfer not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = deleted.to_h

          response.status = 204
        rescue Admin::Repos::EventTransferRepo::MutationError => e
          response.status = if e.is_a?(Admin::Repos::EventTransferRepo::NotFound)
                              404
                            elsif e.is_a?(Admin::Repos::EventTransferRepo::Invalid)
                              422
                            else
                              409
                            end
          response.body = { errors: { e.code => ["occurrence change could not be reverted"] } }.to_json
        rescue Sequel::ForeignKeyConstraintViolation, Sequel::CheckConstraintViolation, Sequel::NotNullConstraintViolation
          response.status = 422
          response.body = { errors: { invalid_transfer: ["occurrence change could not be reverted"] } }.to_json
        end

        private

        def enqueue_change(event, change)
          return unless event

          semester_id = notify.semester_id_for(event[:load_requirement_id])
          notify.enqueue_for(load_requirement_id: event[:load_requirement_id], semester_id:, change:) if semester_id
        end
      end
    end
  end
end
