# frozen_string_literal: true

module Portal
  module Actions
    module Rooms
      # GET /public/schedule/rooms?room_ids[]=...&date=YYYY-MM-DD
      class Occupancy < Portal::Action
        include Deps[
          rooms: "relations.rooms",
          slots: "relations.time_slots",
          schedule_events: "relations.schedule_events",
          validation_contract: "contracts.rooms.occupancy_contract"
        ]

        def handle(request, response)
          params = request.params.to_h
          params[:room_ids] = Array(params[:room_ids]).map(&:to_i).uniq
          return unless validate_or_render(validation_contract, params, response)

          date = Date.iso8601(params[:date].to_s)
          room_rows = rooms.where(id: params[:room_ids]).combine(:building, :room_type).to_a
          resolver = APIGeteway::Queries::RoomOccupancyWindow.new(schedule_events)
          windows = params[:room_ids].to_h do |room_id|
            [room_id, resolver.call(room_id:, anchor: date, date:)]
          end

          payload = room_rows.map do |room|
            serialize_room(room, windows.fetch(room[:id].to_i), date)
          end
          render_json(response, { data: payload })
        rescue ArgumentError, TypeError
          render_json(response, { errors: { date: ["is not a valid date"] } }, status: 422)
        end

        private

        def serialize_room(room, window, date)
          occurrences = window.occurrences.select { |occurrence| occurrence.date == date }
          reservations, events = occurrences.partition { |occurrence| occurrence.state.to_s == "reserved" }
          {
            room: {
              id: room[:id], name: room[:name], number: room[:number],
              building_name: nested_value(room[:building], :name), building_number: nested_value(room[:building], :number)
            },
            events: events.map { |occurrence| serialize_event(occurrence) },
            reservations: reservations.map { |occurrence| serialize_reservation(occurrence) },
            slots: time_slots.map { |slot| serialize_slot(slot, occurrences) }
          }
        end

        def serialize_event(occurrence)
          {
            id: occurrence.id, subject_name: occurrence.subject_name,
            student_group: { display_name: occurrence.group_display_name },
            teachers: Array(occurrence.teachers).map { |teacher| { full_name: teacher_name(teacher) } },
            time_slot: time_slot_hash(occurrence)
          }
        end

        def serialize_reservation(occurrence)
          {
            id: occurrence.id, purpose: occurrence.subject_name,
            teacher: { full_name: teacher_name(Array(occurrence.teachers).first) },
            time_slot: time_slot_hash(occurrence)
          }
        end

        def serialize_slot(slot, occurrences)
          occupied = occurrences.any? { |occurrence| occurrence.time_slot_id.to_i == slot[:id].to_i }
          { time_slot: { id: slot[:id], start_time: slot[:start_time], end_time: slot[:end_time] }, occupied: }
        end

        def time_slot_hash(occurrence)
          { id: occurrence.time_slot_id, start_time: occurrence.time_slot_start_time, end_time: occurrence.time_slot_end_time }
        end

        def teacher_name(teacher)
          return "" unless teacher

          [teacher["last_name"] || teacher[:last_name], teacher["first_name"] || teacher[:first_name],
           teacher["middle_name"] || teacher[:middle_name]].compact.reject { |value| value.to_s.empty? }.join(" ")
        end

        def nested_value(value, key)
          return unless value

          if value.respond_to?(:to_h)
            value.to_h[key.to_sym] || value.to_h[key.to_s]
          elsif value.respond_to?(key)
            value.public_send(key)
          else
            value[key]
          end
        end

        def time_slots
          slots.order(:call_number).to_a
        end
      end
    end
  end
end
