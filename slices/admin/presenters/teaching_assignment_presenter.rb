# frozen_string_literal: true

module Admin
  module Presenters
    class TeachingAssignmentPresenter < Admin::Presenter
      serializer Admin::Serializers::TeachingAssignmentSerializer

      includes "teacher_on_kafedra",
               "teacher_on_kafedra.teacher",
               "teacher_on_kafedra.kafedra",
               "load_requirement",
               "load_requirement.activity_type",
               "load_requirement.curriculum_stream",
               "load_requirement.curriculum_stream.student_group_semester",
               "load_requirement.curriculum_stream.kafedra",
               "load_requirement.curriculum_stream.subject"

      link(:self) { |item, ctx| ctx.url("/admin/teaching_assignments/#{item.id}") }

      affordance :create,  scope: "teaching_assignments:create",  href: "/admin/teaching_assignments",     method: "POST"
      affordance :update,  scope: "teaching_assignments:update",  href: "/admin/teaching_assignments/:id", method: "PATCH"
      affordance :destroy, scope: "teaching_assignments:delete",  href: "/admin/teaching_assignments/:id", method: "DELETE"
    end
  end
end
