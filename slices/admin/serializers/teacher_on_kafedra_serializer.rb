# frozen_string_literal: true

module Admin
  module Serializers
    class TeacherOnKafedraSerializer < Admin::Serializer
      set_type :teacher_on_kafedra

      attributes :pochasovoy
      belongs_to :teacher, serializer: Admin::Serializers::TeacherSerializer
      belongs_to :kafedra, serializer: Admin::Serializers::KafedraSerializer
    end
  end
end