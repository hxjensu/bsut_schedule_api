# frozen_string_literal: true

module Admin
  module Serializers
    class EventForTeacherSerializer < Admin::Serializer
      set_type :event_for_teacher

      belongs_to :schedule_event, serializer: Admin::Serializers::ScheduleEventSerializer
      belongs_to :teacher_on_kafedra, serializer: Admin::Serializers::TeacherOnKafedraSerializer
    end
  end
end