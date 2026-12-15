# frozen_string_literal: true

module Admin
  module Contracts
    module EventTransfers
      class CreateContract < Dry::Validation::Contract
        params do
          required(:event_transfer).hash do
            required(:original_date).value(:date)
            required(:transfer_type).value(included_in?: %w[moved cancelled])
            optional(:new_date).maybe(:date)
            optional(:new_time_slot_id).maybe(:integer)
            optional(:new_room_id).maybe(:integer)
            optional(:new_teacher_on_kafedra_ids).array(:integer)
            optional(:new_room_ids).array(:integer)
            optional(:new_subgroup_number).maybe(:integer, gteq?: 0, lteq?: 2)
            optional(:reason).maybe(:string)
          end
        end

        rule(:event_transfer) do
          transfer = value
          if transfer[:transfer_type] == "moved" && transfer[:new_date].nil?
            key(%i[event_transfer new_date]).failure("is required when transfer_type is 'moved'")
          end

          if transfer[:transfer_type] == "cancelled" &&
             %i[new_date new_time_slot_id new_room_id new_subgroup_number new_teacher_on_kafedra_ids new_room_ids].any? { |field| !transfer[field].nil? }
            key(:event_transfer).failure("a cancelled occurrence cannot have destination overrides")
          end

          { new_teacher_on_kafedra_ids: 0..2, new_room_ids: 0..2 }.each do |field, length|
            next unless transfer.key?(field)

            ids = transfer[field]
            unless ids.is_a?(Array) && length.cover?(ids.length) && ids.uniq.length == ids.length &&
                   ids.all? { |id| id.is_a?(Integer) && id.positive? }
              key([:event_transfer, field]).failure("must contain distinct valid assignment identifiers within the lesson limit")
            end
          end
          if transfer.key?(:new_room_ids) && transfer.key?(:new_room_id)
            key(:event_transfer).failure("use either the room set or the legacy primary room override")
          end
        end
      end
    end
  end
end
