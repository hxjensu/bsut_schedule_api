# frozen_string_literal: true

module Admin
  module Repos
    class TimeSlotRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      DELETE_DEPENDENCIES = {
        event_transfers: :new_time_slot_id,
        room_reservations: :time_slot_id,
        schedule_events: :time_slot_id,
        teacher_time_constraints: :time_slot_id
      }.freeze

      def delete_with_dependency_check(id)
        time_slot_id = Integer(id)

        transaction do
          time_slot = time_slots.dataset.where(id: time_slot_id).for_update.first
          next({ status: :missing }) unless time_slot

          dependencies = DELETE_DEPENDENCIES.each_with_object({}) do |(table, column), counts|
            count = time_slots.dataset.db[table].where(column => time_slot_id).count
            counts[table] = count if count.positive?
          end
          next({ status: :blocked, time_slot:, dependencies: }) if dependencies.any?

          deleted = time_slots.dataset.where(id: time_slot_id).delete
          deleted.positive? ? { status: :deleted, time_slot: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        time_slots.page(page).per_page(per_page).to_a
      end

      def start_time_by_call(call_number)
        time_slots.where(call_number: call_number).one&.start_time
      end
    end
  end
end
