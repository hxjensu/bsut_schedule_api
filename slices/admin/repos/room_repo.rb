# frozen_string_literal: true

require "json"

module Admin
  module Repos
    class RoomRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      DELETE_DEPENDENCIES = {
        assignment_room_references: :room_id,
        event_rooms: :room_id,
        event_transfers: :new_room_id,
        map_rooms: :room_id,
        room_avialabilities: :room_id,
        room_reservations: :room_id,
        schedule_events: :room_id
      }.freeze

      def delete_with_dependency_check(id)
        room_id = Integer(id)

        transaction do
          room = rooms.dataset.where(id: room_id).for_update.first
          next({ status: :missing }) unless room

          dependencies = DELETE_DEPENDENCIES.each_with_object({}) do |(table, column), counts|
            count = rooms.dataset.db[table].where(column => room_id).count
            counts[table] = count if count.positive?
          end
          dated_count = rooms.dataset.db[:event_transfers]
            .where(Sequel.lit("new_room_ids @> ?::jsonb", JSON.generate([room_id]))).count
          dependencies[:dated_assignment_rooms] = dated_count if dated_count.positive?
          next({ status: :blocked, room:, dependencies: }) if dependencies.any?

          deleted = rooms.dataset.where(id: room_id).delete
          deleted.positive? ? { status: :deleted, room: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def search(query, limit: 50)
        escaped = query.to_s.strip.gsub(/[\\%_]/) { |character| "\\#{character}" }
        pattern = "%#{escaped}%"
        ids = rooms.dataset.naked
          .left_join(:buildings, Sequel[:buildings][:id] => Sequel[:rooms][:building_id])
          .where(Sequel.lit(
            "COALESCE(rooms.name, '') ILIKE ? OR COALESCE(rooms.number, '') ILIKE ? OR COALESCE(buildings.number::text, '') ILIKE ?",
            pattern, pattern, pattern
          ))
          .select(Sequel[:rooms][:id]).distinct.limit(limit).all.map { |row| row[:id] }
        return [] if ids.empty?

        by_id = aggregate.where(id: ids).to_a.to_h { |room| [room.id, room] }
        ids.filter_map { |id| by_id[id] }
      end

      def occupancy_status(room_id, current_time = Time.now)
        day_info = current_time.wday == 0 ? 7 : current_time.wday
        week_info = week_types.id_by_time(current_time)

        available_slots = time_slots.upcoming(current_time).to_a
        slot_ids = available_slots.map(&:id)

        return { current: nil, next: nil } if slot_ids.empty?

        events = schedule_events
          .where(
            room_id: room_id,
            day_of_week: day_info,
            week_type_id: week_info[:id],
            time_slot_id: slot_ids
          )
          .to_a

        build_response(available_slots, events, current_time)
      end

      private

      def aggregate
        rooms.combine(:building, :room_type)
      end

      def build_response(slots, events, current_time)
        t = current_time.strftime('%H:%M:%S')

        current_slot = slots.find { |s| s.start_time.strftime('%H:%M:%S') <= t && s.end_time.strftime('%H:%M:%S') >= t } || slots.first
        next_slot = slots.size > 1 && slots.first != slots.last ? slots.last : nil

        {
          current: format_event(current_slot, events),
          next: format_event(next_slot, events)
        }
      end

      def format_event(slot, events)
        return nil unless slot

        event = events.find { |e| e.time_slot_id == slot.id }

        {
          time_range: "#{slot.start_time.strftime('%H:%M')} - #{slot.end_time.strftime('%H:%M')}",
          is_occupied: !event.nil?
        }
      end
    end
  end
end
