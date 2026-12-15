# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleEvents
      # POST /admin/schedule_events/:id/transfers
      # Moves or cancels one occurrence of a recurring schedule_events template,
      # without touching the template itself.
      class Transfers < Admin::Action
        authorize_as resource: "event_transfers", action: :create

        include Deps[
          repo:                "repos.event_transfer_repo",
          event_repo:          "repos.schedule_event_repo",
          notify:              "scheduling.notify_schedule_changed",
          validation_contract: "contracts.event_transfers.create_contract",
          presenter:           "presenters.event_transfer_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          # Bind this single-event operation to its route parent, independently
          # of unrelated payload keys used by the separate batch/swap endpoints.
          authorizer.authorize!(current_account, resource: "event_transfers", action: :create,
                                params: { id: request.params[:id] })

          attrs = validation_contract.call(request.params.to_h).to_h.fetch(:event_transfer).merge(
            schedule_event_id: request.params[:id],
            created_by_id:     current_account.id
          )
          Array(attrs[:new_teacher_on_kafedra_ids]).each do |membership_id|
            authorizer.authorize!(current_account, resource: "event_teachers", action: :create,
                                  params: { event_teacher: { event_id: request.params[:id], teacher_on_kafedra_id: membership_id } })
          end
          record = nil
          event_repo.with_placement_lock do
            record = repo.create_for_occurrence(event_id: request.params[:id], attributes: attrs)
            enqueue_change(event_repo.load_one_for_update(request.params[:id]), :transferred)
          end
          present(request, response, presenter, record, status: 201)
        rescue Admin::Authorization::Forbidden
          render_json(response, { error: "forbidden" }, status: 403)
        rescue Admin::Repos::EventTransferRepo::MutationError => e
          render_mutation_error(response, e, status: 409)
        rescue Sequel::UniqueConstraintViolation
          render_mutation_error(response, :duplicate_occurrence, status: 409)
        rescue Sequel::ForeignKeyConstraintViolation, Sequel::CheckConstraintViolation, Sequel::NotNullConstraintViolation
          render_mutation_error(response, :invalid_transfer, status: 422)
        end

        private

        def enqueue_change(event, change)
          return unless event

          semester_id = notify.semester_id_for(event[:load_requirement_id])
          notify.enqueue_for(load_requirement_id: event[:load_requirement_id], semester_id:, change:) if semester_id
        end

        def render_mutation_error(response, error, status:)
          response.status = if error.is_a?(Admin::Repos::EventTransferRepo::NotFound)
                              404
                            elsif error.is_a?(Admin::Repos::EventTransferRepo::Invalid)
                              422
                            else
                              status
                            end
          code = error.respond_to?(:code) ? error.code : error
          response.body = { errors: { code => ["occurrence change could not be applied"] } }.to_json
        end
      end
    end
  end
end
