# frozen_string_literal: true

require_relative "../../../../lib/api_geteway/queries/schedule_occurrences"
require_relative "../../../../lib/api_geteway/queries/semester_resolver"

# No DB needed: OccurrenceWindow/SemesterContext are plain Structs, built
# directly here to exercise the serializer in isolation.
RSpec.describe Portal::Serializers::OccurrenceWindowSerializer do
  let(:window) do
    APIGeteway::Queries::OccurrenceWindow.new(
      anchor_date: Date.parse("2026-10-01"),
      start_date: Date.parse("2026-09-29"),
      end_date: Date.parse("2026-10-12"),
      weeks: [
        { start_date: Date.parse("2026-09-29"), end_date: Date.parse("2026-10-05"),
          parity: "even", iso_week: 40, is_current: true },
        { start_date: Date.parse("2026-10-06"), end_date: Date.parse("2026-10-12"),
          parity: "odd", iso_week: 41, is_current: false }
      ],
      occurrences: [],
      transfers: [],
      holidays: []
    )
  end

  let(:semester) do
    APIGeteway::Queries::SemesterContext.new(
      group_semester_id: 501, semester_id: 501, semester_number: 1,
      start_year: 2026, end_year: 2027,
      start_date: Date.parse("2026-09-01"), end_date: Date.parse("2027-01-25"),
      label: "1 семестр 2026/2027", period_kind: "lecture_week"
    )
  end

  it "includes period_kind on meta.semester" do
    body = JSON.parse(described_class.call(window, semester: semester))

    expect(body.dig("meta", "semester", "period_kind")).to eq("lecture_week")
  end

  it "includes period_kind on each entry of meta.semesters" do
    body = JSON.parse(described_class.call(window, semesters: [semester]))

    expect(body.dig("meta", "semesters", 0, "period_kind")).to eq("lecture_week")
  end

  it "keeps meta.semester nil when no semester is passed" do
    body = JSON.parse(described_class.call(window))

    expect(body.dig("meta", "semester")).to be_nil
  end
end
