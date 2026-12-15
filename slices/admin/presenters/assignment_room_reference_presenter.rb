# frozen_string_literal: true

module Admin
  module Presenters
    class AssignmentRoomReferencePresenter < Admin::Presenter
      serializer Admin::Serializers::AssignmentRoomReferenceSerializer

      includes "room",
               "teaching_assignment",
               "teaching_assignment.teacher_on_kafedra",
               "teaching_assignment.teacher_on_kafedra.teacher",
               "teaching_assignment.teacher_on_kafedra.kafedra",
               "teaching_assignment.load_requirement",
               "teaching_assignment.load_requirement.activity_type",
               "teaching_assignment.load_requirement.curriculum_stream",
               "teaching_assignment.load_requirement.curriculum_stream.subject",
               "teaching_assignment.load_requirement.curriculum_stream.kafedra"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)                 { |arr, ctx| ctx.url("/admin/assignment_room_references/#{arr.id}") }
      link(:room)                 { |arr, ctx| ctx.url("/admin/rooms/#{arr.room_id}") }
      link(:teaching_assignment)  { |arr, ctx| ctx.url("/admin/teaching_assignments/#{arr.teaching_assignment_id}") }
      link(:public_room_schedule) { |arr, ctx| ctx.url("/public/rooms/#{arr.room_id}/schedule") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "assignment_room_references:create",  href: "/admin/assignment_room_references",     method: "POST"
      affordance :update,  scope: "assignment_room_references:update",  href: "/admin/assignment_room_references/:id", method: "PATCH"
      affordance :destroy, scope: "assignment_room_references:delete",  href: "/admin/assignment_room_references/:id", method: "DELETE"
    end
  end
end
