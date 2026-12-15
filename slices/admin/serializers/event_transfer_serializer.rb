# frozen_string_literal: true

module Admin
  module Serializers
    class EventTransferSerializer < Admin::Serializer
      set_type :event_transfer

      attributes :schedule_event_id, :original_date, :transfer_type, :new_date,
                 :new_time_slot_id, :new_room_id, :new_subgroup_number, :cancelled_at_destination,
                 :new_teacher_on_kafedra_ids, :new_room_ids, :assignment_history, :reason, :created_by_id, :created_at
    end
  end
end
