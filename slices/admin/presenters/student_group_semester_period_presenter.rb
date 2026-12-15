# frozen_string_literal: true

module Admin
  module Presenters
    class StudentGroupSemesterPeriodPresenter < Admin::Presenter
      serializer Admin::Serializers::StudentGroupSemesterPeriodSerializer

      link(:student_group_semester) do |p, ctx|
        ctx.url("/admin/student_group_semesters/#{p.student_group_semester_id}")
      end

      affordance :upsert, scope: "student_group_semester_periods:create",
                 href: "/admin/student_group_semesters/:student_group_semester_id/periods", method: "POST"
    end
  end
end
