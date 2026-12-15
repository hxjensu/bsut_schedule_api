# frozen_string_literal: true

module Admin
  module Serializers
    class ScheduleEventSerializer < Admin::Serializer
      set_type :schedule_event

      attributes :status, :subgroup_number, :is_manual_change,
                 :change_reason, :error, :sovmestitel, :day_of_week, :specific_date

      belongs_to :study_load_requirement,
                 serializer: Admin::Serializers::StudyLoadRequirementSerializer,
                 id_method_name: :load_requirement_id
      belongs_to :time_slot,  serializer: Admin::Serializers::TimeSlotSerializer
      belongs_to :room,       serializer: Admin::Serializers::RoomSerializer
      belongs_to :week_type,  serializer: Admin::Serializers::WeekTypeSerializer
      has_many   :event_teachers, serializer: Admin::Serializers::EventTeacherSerializer
    end
  end
end
