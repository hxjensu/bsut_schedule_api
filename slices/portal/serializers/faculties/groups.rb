# frozen_string_literal: true

# Date-resolved groups shape (spec "Faculty groups (date-resolved)" section) —
# plain JSON, not JSON:API, matching Portal::Serializers::OccurrenceWindowSerializer's
# D6 treatment. `resource` is { groups:, anchor_date: }, groups being the Array
# of hashes returned by APIGeteway::Queries::SemesterResolver#active_for_faculty.
class Portal::Serializers::Faculties::Groups
  def call(resource)
    {
      meta: {
        resolved_at: APIGeteway::Calendar::Clock.now.iso8601,
        anchor_date: resource[:anchor_date].to_s,
        timezone: "Europe/Moscow"
      },
      groups: resource[:groups].map { |g| group_hash(g) }
    }.to_json
  end

  private

  def group_hash(g)
    {
      group_semester_id: g[:group_semester_id],
      group_id: g[:group_id],
      course: g[:course],
      speciality_name: g[:speciality_name],
      funding_basis: g[:funding_basis],
      students_now: g[:students_now],
      year_of_admission: g[:year_of_admission]&.to_s,
      duration_of_study: g[:duration_of_study],
      semester: semester_hash(g[:semester])
    }
  end

  def semester_hash(ctx)
    return nil unless ctx

    {
      semester_id: ctx.semester_id,
      number: ctx.semester_number,
      label: ctx.label,
      start_date: ctx.start_date.to_s,
      end_date: ctx.end_date.to_s,
      period_kind: ctx.period_kind
    }
  end
end
