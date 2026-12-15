# frozen_string_literal: true

module Admin
  module Serializers
    class ScheduleGridRowSerializer < Admin::Serializer
      set_type :schedule_grid_row

      attribute(:day_of_week)           { |r| r.day_of_week }
      attribute(:specific_date)         { |r| r.specific_date&.to_s }
      attribute(:subgroup_number)       { |r| r.subgroup_number }
      attribute(:status)                { |r| r.status }
      attribute(:is_manual_change)      { |r| r.is_manual_change }
      attribute(:time_slot_id)          { |r| r.time_slot_id }
      attribute(:time_slot_start_time)  { |r| r.time_slot_start_time }
      attribute(:time_slot_end_time)    { |r| r.time_slot_end_time }
      attribute(:week_type_id)          { |r| r.week_type_id }
      attribute(:week_type_name)        { |r| r.week_type_name }
      attribute(:room_id)               { |r| r.room_id }
      attribute(:room_name)             { |r| r.room_name }
      attribute(:room_number)           { |r| r.room_number }
      # Rooms beyond the primary one (event_rooms). Usually empty — the admin
      # grid renders them as a "+N" badge next to the primary room.
      attribute(:additional_rooms)      { |r| r.additional_rooms || [] }
      attribute(:subject_id)            { |r| r.subject_id }
      attribute(:subject_name)          { |r| r.subject_name }
      attribute(:subject_short_name)    { |r| r.subject_short_name }
      attribute(:load_requirement_id)   { |r| r.load_requirement_id }
      attribute(:group_id)              { |r| r.group_id }
      attribute(:group_year_of_admission) { |r| r.group_year_of_admission }
      attribute(:group_semester_id)     { |r| r.group_semester_id }
      attribute(:course)                { |r| r.course }
      # Which group this class belongs to. Load-bearing for the teacher and room
      # schedule views: those list one teacher's / one room's classes across many
      # groups, and without the group name a row does not say who it is for.
      attribute(:speciality_name)       { |r| r.speciality_name }
      attribute(:group_display_name)    { |r| r.group_display_name }
      attribute(:kafedra_id)            { |r| r.kafedra_id }
      attribute(:kafedra_name)          { |r| r.kafedra_name }
      attribute(:activity_type_id)      { |r| r.activity_type_id }
      attribute(:activity_type_name)    { |r| r.activity_type_name }
      attribute(:teachers)              { |r| r.teachers }
    end
  end
end
