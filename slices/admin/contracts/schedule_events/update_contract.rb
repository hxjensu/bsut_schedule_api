# frozen_string_literal: true

module Admin
  module Contracts
    module ScheduleEvents
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:schedule_event).hash do
            optional(:load_requirement_id).value(:integer)
            optional(:time_slot_id).value(:integer)
            optional(:room_id).maybe(:integer)
            optional(:week_type_id).value(:integer)
            optional(:status).maybe(:string, included_in?: %w[scheduled cancelled modified])
            optional(:subgroup_number).maybe(:integer)
            optional(:is_manual_change).maybe(:bool)
            optional(:change_reason).maybe(:string)
            optional(:error).maybe(:string)
            optional(:sovmestitel).maybe(:integer)
            # day_of_week is optional on partial updates (only required at create).
            optional(:day_of_week).value(:integer, included_in?: 1..6)
            optional(:specific_date).maybe(:date)
            optional(:teacher_on_kafedra_ids).value(:array)
            optional(:event_room_ids).value(:array)
          end
        end
      end
    end
  end
end
