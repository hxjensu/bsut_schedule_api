# frozen_string_literal: true

# Serializes APIGeteway::Queries::ScheduleGridRow Struct instances for the portal.
# Exposes only safe, public-facing fields. Internal IDs (room_id, subject_id,
# kafedra_id, activity_type_id, etc.) and admin-only fields are excluded.
class Portal::Serializers::ScheduleGridRowSerializer < Portal::Serializer
  set_type :schedule_grid_row

  attribute(:day_of_week)          { |r| r.day_of_week }
  attribute(:specific_date)        { |r| r.specific_date&.to_s }
  attribute(:subgroup_number)      { |r| r.subgroup_number }
  attribute(:status)               { |r| r.status }
  attribute(:time_slot_start_time) { |r| r.time_slot_start_time }
  attribute(:time_slot_end_time)   { |r| r.time_slot_end_time }
  attribute(:week_type_name)       { |r| r.week_type_name }
  attribute(:room_name)            { |r| r.room_name }
  attribute(:room_number)          { |r| r.room_number }
  attribute(:subject_name)         { |r| r.subject_name }
  attribute(:subject_short_name)   { |r| r.subject_short_name }
  attribute(:group_semester_id)    { |r| r.group_semester_id }
  attribute(:course)               { |r| r.course }
  attribute(:kafedra_name)         { |r| r.kafedra_name }
  attribute(:activity_type_name)   { |r| r.activity_type_name }
  attribute(:teachers)             { |r| r.teachers }
  attribute(:speciality_name)      { |r| r.speciality_name }
  attribute(:group_display_name)   { |r| r.group_display_name }
end
