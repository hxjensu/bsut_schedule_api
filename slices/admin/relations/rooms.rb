# frozen_string_literal: true

require "api_geteway/queries/occurrence_filter"
require "set"

module Admin
  module Relations
    class Rooms < Admin::DB::Relation
      schema :rooms, infer: true do 
        associations do 
          belongs_to :room_type
          belongs_to :building

          has_many :room_avialabilities
          has_many :schedule_events
        end
      end

      def has_occupied?(room_id:, week_type_id:, day_of_week:, time_slot_id:, semester_id: nil, specific_date: nil,
                        except_event_id: nil)
        query = schedule_events
          .exclude(Sequel[:schedule_events][:status] => "cancelled")
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .join(:student_group_semesters, id: Sequel[:curriculum_streams][:group_semester_id])
          .where(
            Sequel[:schedule_events][:room_id] => room_id,
            Sequel[:schedule_events][:time_slot_id] => time_slot_id
          )
          .where(APIGeteway::Queries::OccurrenceFilter.condition(day_of_week: day_of_week, week_type_id: week_type_id, specific_date: specific_date))

        query = query.where(Sequel[:student_group_semesters][:semester_id] => semester_id) if semester_id
        query = query.exclude(Sequel[:schedule_events][:id] => except_event_id) if except_event_id
        query.exist?
      end

      def about(id)
        rooms.where(id: id).combine(:room_types, :buildings).one
      end

      def capacities_for(ids)
        normalized_ids = ids.compact.map(&:to_i).uniq
        return {} if normalized_ids.empty?

        rooms.where(id: normalized_ids).to_a.to_h do |room|
          id = room.respond_to?(:id) ? room.id : (room[:id] || room["id"])
          capacity = room.respond_to?(:capacity) ? room.capacity : (room[:capacity] || room["capacity"])
          [id.to_i, capacity]
        end
      end

      # Return room/time/week-type tuples blocked by dated reservations within
      # the selected group-semester date ranges. Special calendar periods replace
      # ordinary parity for the affected group-semester on that date.
      def reserved_slots_for(room_ids:, group_semester_ids:)
        room_ids = room_ids.compact.map(&:to_i).uniq
        group_semester_ids = group_semester_ids.compact.map(&:to_i).uniq
        return Set.new if room_ids.empty? || group_semester_ids.empty?

        db = dataset.db
        semester_periods = db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_ids, period_kind: "semester")
          .select(:student_group_semester_id, :start_date, :end_date).all
        return Set.new if semester_periods.empty?

        first_date = semester_periods.map { |period| period[:start_date] }.compact.min
        last_date = semester_periods.map { |period| period[:end_date] }.compact.max
        return Set.new unless first_date && last_date

        reservations = db[:room_reservations]
          .where(room_id: room_ids, status: "active")
          .where { (reserved_date >= Date.today) & (reserved_date >= first_date) & (reserved_date <= last_date) }
          .select(:room_id, :time_slot_id, :reserved_date)
          .all
        return Set.new if reservations.empty?

        special_periods = db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_ids,
                 period_kind: APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS)
          .select(:student_group_semester_id, :period_kind, :start_date, :end_date)
          .all.group_by { |period| period[:student_group_semester_id] }
        blocked = Set.new
        reservations.each do |reservation|
          date = reservation[:reserved_date]
          weekday = APIGeteway::WeekParity.day_of_week(date)
          next unless weekday.between?(1, 6)

          semester_periods.each do |period|
            next unless date.between?(period[:start_date], period[:end_date])

            kind = Array(special_periods[period[:student_group_semester_id]]).find do |special|
              date.between?(special[:start_date], special[:end_date])
            end&.fetch(:period_kind)
            APIGeteway::WeekParity.codes_for_period(date, kind).each do |week_code|
              blocked << [reservation[:room_id].to_i, weekday, reservation[:time_slot_id].to_i, week_code.to_s]
            end
          end
        end
        blocked
      end

      def reservation_conflict?(room_ids:, group_semester_ids:, week_type_code:, day_of_week:, time_slot_id:,
                                specific_date: nil)
        room_ids = room_ids.compact.map(&:to_i).reject(&:zero?).uniq
        return false if room_ids.empty?

        if specific_date
          date = specific_date.is_a?(Date) ? specific_date : Date.parse(specific_date.to_s)
          return dataset.db[:room_reservations]
            .where(room_id: room_ids, reserved_date: date, time_slot_id: time_slot_id.to_i, status: "active")
            .get(:id) != nil
        end

        blocked = reserved_slots_for(room_ids:, group_semester_ids:)
        room_ids.any? do |room_id|
          blocked.include?([room_id, day_of_week.to_i, time_slot_id.to_i, week_type_code.to_s])
        end
      end
    end
  end
end
