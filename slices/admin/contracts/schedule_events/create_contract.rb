# frozen_string_literal: true

module Admin
  module Contracts
    module ScheduleEvents
      class CreateContract < Dry::Validation::Contract
        params do
          required(:schedule_event).hash do
            required(:load_requirement_id).value(:integer)
            required(:time_slot_id).value(:integer)
            optional(:room_id).maybe(:integer)
            required(:week_type_id).value(:integer)
            required(:status).filled(:string, included_in?: %w[scheduled cancelled modified])
            optional(:subgroup_number).maybe(:integer)
            optional(:is_manual_change).maybe(:bool)
            optional(:change_reason).maybe(:string)
            required(:day_of_week).value(:integer)
            # Present = one-off placement on that calendar date instead of a weekly
            # recurrence; day_of_week is re-derived from it server-side.
            optional(:specific_date).maybe(:date)
            optional(:error).maybe(:string)
            optional(:sovmestitel).maybe(:integer)
            # Teacher assignments to create alongside the event (event_teachers rows).
            optional(:teacher_on_kafedra_ids).value(:array)
            optional(:event_room_ids).value(:array)
          end
        end
      end
    end
  end
end
