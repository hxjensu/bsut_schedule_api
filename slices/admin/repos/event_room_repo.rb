# frozen_string_literal: true

module Admin
  module Repos
    # Additional rooms for a schedule event. The event's PRIMARY room lives in
    # schedule_events.room_id and is never represented here — see the
    # create_event_rooms migration for why the split exists.
    class EventRoomRepo < Admin::DB::Repo
      commands :create, delete: :by_pk

      def for_event(event_id)
        event_rooms
          .where(event_id: event_id.to_i)
          .combine(:room)
          .to_a
      end

      def ids_for_event(event_id)
        event_rooms.where(event_id: event_id.to_i).to_a.map { |row| row[:room_id].to_i }
      end

      def replace_for_event(event_id:, room_ids:)
        event_rooms.where(event_id: event_id.to_i).delete
        room_ids.map(&:to_i).uniq.each { |room_id| create(event_id: event_id.to_i, room_id:) }
      end

      # The event's primary room, or nil when the event does not exist.
      def primary_room_id(event_id)
        # ROM::Struct#fetch takes no default argument (unlike Hash#fetch).
        schedule_events.where(id: event_id.to_i).one&.room_id
      end

      def exists?(event_id:, room_id:)
        !event_rooms.where(event_id: event_id.to_i, room_id: room_id.to_i).one.nil?
      end

      def event_exists?(event_id)
        !schedule_events.where(id: event_id.to_i).one.nil?
      end

      def room_exists?(room_id)
        !rooms.where(id: room_id.to_i).one.nil?
      end
    end
  end
end
