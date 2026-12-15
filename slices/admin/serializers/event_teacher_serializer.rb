# frozen_string_literal: true

module Admin
  module Serializers
    class EventTeacherSerializer < Admin::Serializer
      set_type :event_teacher

      belongs_to :teacher_on_kafedra, serializer: Admin::Serializers::TeacherOnKafedraSerializer
    end
  end
end
