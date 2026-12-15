# frozen_string_literal: true

module Admin
  module Presenters
    class ScheduleEventPresenter < Admin::Presenter
      serializer Admin::Serializers::ScheduleEventSerializer

      includes "room",
               "time_slot",
               "week_type",
               "study_load_requirement",
               "study_load_requirement.activity_type",
               "study_load_requirement.curriculum_stream",
               "study_load_requirement.curriculum_stream.subject",
               "study_load_requirement.curriculum_stream.kafedra",
               "study_load_requirement.curriculum_stream.student_group_semester",
               "study_load_requirement.curriculum_stream.student_group_semester.semester",
               "study_load_requirement.curriculum_stream.student_group_semester.student_group",
               "study_load_requirement.curriculum_stream.student_group_semester.student_group.speciality",
               "event_teachers",
               "event_teachers.teacher_on_kafedra",
               "event_teachers.teacher_on_kafedra.teacher",
               "event_teachers.teacher_on_kafedra.kafedra"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)             { |e, ctx| ctx.url("/admin/schedule_events/#{e.id}") }
      link(:load_requirement) { |e, ctx| ctx.url("/admin/study_load_requirements/#{e.load_requirement_id}") }
      link(:room)             { |e, ctx| e.room_id ? ctx.url("/admin/rooms/#{e.room_id}") : nil }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,           scope: "schedule_events:create",
                 href: "/admin/schedule_events",                     method: "POST"
      affordance :update,           scope: "schedule_events:update",
                 href: "/admin/schedule_events/:id",                 method: "PATCH"
      affordance :destroy,          scope: "schedule_events:delete",
                 href: "/admin/schedule_events/:id",                 method: "DELETE"
      affordance :from_recommendation, scope: "schedule_events:create",
                 href: "/admin/schedule_events/from_recommendation", method: "POST"
      affordance :recommendations,  scope: "schedule_recommendations:create",
                 href: "/admin/schedule_recommendations",            method: "POST"
    end
  end
end
