# frozen_string_literal: true

# Serializes APIGeteway::Queries::RoomOccupancyNow::GroupNowResult Struct.
# The `current` attribute maps current_events (Array<ScheduleGridRow>) to a
# safe hash array — no internal IDs are exposed.
class Portal::Serializers::GroupNowSerializer < Portal::Serializer
  set_type :group_now
  set_id :group_semester_id

  attribute(:resolved_at)    { |r| r.resolved_at&.iso8601 }
  attribute(:day_of_week)    { |r| r.day_of_week }
  attribute(:week_type_name) { |r| r.week_type_name }
  attribute(:time_range)     { |r| r.time_range }
  attribute(:has_class)      { |r| r.has_class }
  attribute(:current) do |r|
    r.current_events.map do |event|
      {
        room_name:          event.room_name,
        room_number:        event.room_number,
        # A class can run in more than one room; show them all on "what's on now".
        additional_rooms:   event.additional_rooms || [],
        subject_name:       event.subject_name,
        subject_short_name: event.subject_short_name,
        course:             event.course,
        kafedra_name:       event.kafedra_name,
        activity_type_name: event.activity_type_name,
        subgroup_number:    event.subgroup_number,
        teachers:           event.teachers
      }
    end
  end
end
