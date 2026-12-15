# frozen_string_literal: true

module Admin
  module Serializers
    module Teachers
      # Serializes APIGeteway::Queries::TeacherNotice::NoticeReport (returned by
      # Admin::Repos::TeacherNoticeRepo#call) into the plain-JSON shape the
      # frontend's `NoticeReport` type (apps/frontend/src/lib/api.ts) expects. NOT
      # a JSONAPI::Serializer subclass — deliberately, same "plain payload"
      # precedent as Admin::Serializers::OccurrenceWindowSerializer (spec decision
      # D6, docs/superpowers/specs/2026-07-31-date-resolved-schedule-design.md).
      class Notice
        def call(report)
          {
            meta: {
              teacher: serialize_teacher(report.teacher),
              period_kind: report.period_kind,
              period_label: report.period_label,
              start_date: fmt_date(report.start_date),
              end_date: fmt_date(report.end_date),
              semester: serialize_semester(report)
            },
            rows: report.rows.map { |r| serialize_row(r) }
          }.to_json
        end

        private

        def serialize_teacher(teacher)
          return nil unless teacher

          {
            id: teacher[:id],
            last_name: teacher[:last_name],
            first_name: teacher[:first_name],
            middle_name: teacher[:middle_name]
          }
        end

        # Shaped like the frontend's `SemesterContext` (api.ts) — but note
        # `group_semester_id` is intentionally absent: this teacher can span
        # several group-semesters within one semester, so there is no single one
        # to report. start_date/end_date here are the notice's own resolved
        # period range (the semester itself carries no dates of its own — see
        # SemesterResolver's module comment), not necessarily the 'semester'
        # period's dates when period_kind != "semester".
        def serialize_semester(report)
          return nil unless report.semester_number

          {
            semester_id: report.semester_id,
            number: report.semester_number,
            label: "#{report.semester_number} семестр #{report.semester_start_year}/#{report.semester_end_year}",
            start_date: fmt_date(report.start_date),
            end_date: fmt_date(report.end_date)
          }
        end

        def serialize_row(row)
          {
            date: fmt_date(row.date),
            weekday: row.weekday,
            time_slot_start_time: fmt_time(row.time_slot_start_time),
            time_slot_end_time: fmt_time(row.time_slot_end_time),
            call_number: row.call_number,
            groups: row.groups,
            activity_type_name: row.activity_type_name,
            subject_name: row.subject_name,
            rooms: row.rooms
          }
        end

        def fmt_date(value)
          return nil if value.nil?
          return value if value.is_a?(String)

          value.respond_to?(:strftime) ? value.strftime("%Y-%m-%d") : value.to_s
        end

        def fmt_time(value)
          return nil if value.nil?
          return value if value.is_a?(String)

          value.respond_to?(:strftime) ? value.strftime("%H:%M:%S") : value.to_s
        end
      end
    end
  end
end
