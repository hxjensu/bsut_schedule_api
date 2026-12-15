# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleEvents
      # POST /admin/schedule_events/:id/swap
      # Exchanges one occurrence of this event with one occurrence of another event:
      # each takes over the other's date, time slot and room. Both event_transfers rows
      # are written in a single transaction, so a rejected second leg rolls the first
      # one back instead of leaving two classes in an inconsistent half-moved state.
      class Swap < Admin::Action
        authorize_as resource: "event_transfers", action: :create

        include Deps[
          repo:                "repos.event_transfer_repo",
          event_repo:          "repos.schedule_event_repo",
          notify:              "scheduling.notify_schedule_changed",
          validation_contract: "contracts.event_transfers.swap_contract",
          presenter:           "presenters.event_transfer_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          swap          = request.params[:swap]
          records = nil
          event_repo.with_placement_lock do
            records = repo.swap_occurrences(
              source_event_id: request.params[:id],
              source_date:     swap[:source_date],
              target_event_id: swap[:target_event_id],
              target_date:     swap[:target_date],
              created_by_id:   current_account.id,
              reason:          swap[:reason]
            )
            [request.params[:id], swap[:target_event_id]].uniq.each do |event_id|
              enqueue_change(event_repo.load_one_for_update(event_id), :swapped)
            end
          end

          present(request, response, presenter, records, status: 201)
        rescue Admin::Repos::EventTransferRepo::MutationError => e
          render_mutation_error(response, e, status: 409)
        rescue Sequel::UniqueConstraintViolation
          render_mutation_error(response, :duplicate_occurrence, status: 409)
        rescue Sequel::ForeignKeyConstraintViolation, Sequel::CheckConstraintViolation, Sequel::NotNullConstraintViolation
          render_mutation_error(response, :invalid_swap, status: 422)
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
          response.body = { errors: { code => ["occurrence swap could not be applied"] } }.to_json
        end
      end
    end
  end
end
