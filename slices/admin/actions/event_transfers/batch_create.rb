# frozen_string_literal: true

module Admin
  module Actions
    module EventTransfers
      class BatchCreate < Admin::Action
        authorize_as resource: "event_transfers", action: :create

        include Deps[
          repo: "repos.event_transfer_repo",
          event_repo: "repos.schedule_event_repo",
          notify: "scheduling.notify_schedule_changed",
          validation_contract: "contracts.event_transfers.batch_contract",
          presenter: "presenters.event_transfer_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          batch = request.params[:batch]
          moves = batch[:moves].map(&:to_h)
          records = nil
          event_repo.with_placement_lock do
            records = repo.move_batch(moves:, created_by_id: current_account.id, reason: batch[:reason])
            moves.map { |move| move[:event_id] }.uniq.each do |event_id|
              event = event_repo.load_one_for_update(event_id)
              next unless event

              semester_id = notify.semester_id_for(event[:load_requirement_id])
              notify.enqueue_for(load_requirement_id: event[:load_requirement_id], semester_id:, change: :transferred) if semester_id
            end
          end
          present(request, response, presenter, records, status: 201)
        rescue Admin::Repos::EventTransferRepo::MutationError => e
          render_error(response, e, status: e.is_a?(Admin::Repos::EventTransferRepo::Invalid) ? 422 : 409)
        rescue Sequel::UniqueConstraintViolation
          render_error(response, :duplicate_occurrence, status: 409)
        rescue Sequel::ForeignKeyConstraintViolation, Sequel::CheckConstraintViolation, Sequel::NotNullConstraintViolation
          render_error(response, :invalid_transfer, status: 422)
        end

        private

        def render_error(response, error, status:)
          response.status = error.is_a?(Admin::Repos::EventTransferRepo::NotFound) ? 404 : status
          code = error.respond_to?(:code) ? error.code : error
          response.body = { errors: { code => ["occurrence changes could not be applied"] } }.to_json
        end
      end
    end
  end
end
