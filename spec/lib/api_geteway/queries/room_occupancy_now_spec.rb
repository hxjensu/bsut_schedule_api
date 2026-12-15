# frozen_string_literal: true

require "spec_helper"
require_relative "../../../../lib/api_geteway/queries/schedule_grid"
require_relative "../../../../lib/api_geteway/queries/room_occupancy_now"

RSpec.describe APIGeteway::Queries::RoomOccupancyNow do
  let(:mock_grid)       { instance_double(APIGeteway::Queries::ScheduleGrid) }
  let(:mock_time_slots) { double("time_slots") }
  let(:mock_week_types) { double("week_types") }
  let(:query) do
    described_class.new(
      schedule_grid: mock_grid,
      time_slots:    mock_time_slots,
      week_types:    mock_week_types
    )
  end

  # A reusable fake time slot struct that mimics what a relation row/struct would expose.
  let(:fake_slot) do
    start_t = Time.new(2026, 1, 1, 8, 0, 0)
    end_t   = Time.new(2026, 1, 1, 9, 30, 0)
    double("time_slot", id: 1, start_time: start_t, end_time: end_t)
  end

  let(:fake_week_type) { { id: 2, name: "Числитель" } }

  # Monday at 08:30 — within class hours
  let(:monday_morning) { Time.new(2026, 6, 15, 8, 30, 0) } # wday = 1

  # A minimal fake ScheduleGridRow
  let(:fake_event) do
    APIGeteway::Queries::ScheduleGridRow.new(
      id: 99, day_of_week: 1, subgroup_number: nil, status: "active",
      is_manual_change: false, time_slot_id: 1,
      time_slot_start_time: fake_slot.start_time, time_slot_end_time: fake_slot.end_time,
      week_type_id: 2, week_type_name: "Числитель",
      room_id: 5, room_name: "Ауд. 101", room_number: "101",
      subject_id: 10, subject_name: "Математика", subject_short_name: "Мат.",
      group_id: 3, group_year_of_admission: Time.new(2022, 1, 1), group_semester_id: 7,
      course: 4, kafedra_id: 1, kafedra_name: "Кафедра 1",
      activity_type_id: 1, activity_type_name: "Лекція",
      teachers: [], speciality_name: "Інформатика",
      group_display_name: "Інформатика 4 курс"
    )
  end

  # Shared setup: common stubs for a "within class hours" scenario
  def stub_time_context_with_slot
    allow(mock_week_types).to receive(:id_by_time).and_return(fake_week_type)
    allow(mock_time_slots).to receive(:current_slot).and_return(fake_slot)
  end

  def stub_time_context_outside_hours
    allow(mock_week_types).to receive(:id_by_time).and_return(fake_week_type)
    allow(mock_time_slots).to receive(:current_slot).and_return(nil)
  end

  # ---------------------------------------------------------------------------
  # #status — room occupancy
  # ---------------------------------------------------------------------------
  describe "#status" do
    context "when there is a matching event (room is occupied)" do
      before do
        stub_time_context_with_slot
        allow(mock_grid).to receive(:for_room_cell).and_return([fake_event])
      end

      it "returns is_occupied: true" do
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.is_occupied).to be true
      end

      it "returns current_events with the matching event" do
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.current_events).to eq([fake_event])
      end

      it "populates room_id, day_of_week, week_type_id, time_slot_id on the result" do
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.room_id).to eq(5)
        expect(result.day_of_week).to eq(1)
        expect(result.week_type_id).to eq(2)
        expect(result.time_slot_id).to eq(1)
      end

      it "formats time_range as HH:MM - HH:MM" do
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.time_range).to eq("08:00 - 09:30")
      end
    end

    context "when there is no matching event (room is vacant)" do
      before do
        stub_time_context_with_slot
        allow(mock_grid).to receive(:for_room_cell).and_return([])
      end

      it "returns is_occupied: false" do
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.is_occupied).to be false
      end

      it "returns current_events: []" do
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.current_events).to eq([])
      end
    end

    context "when outside class hours (current_slot returns nil)" do
      before { stub_time_context_outside_hours }

      it "returns is_occupied: false without querying the grid" do
        expect(mock_grid).not_to receive(:for_room_cell)
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.is_occupied).to be false
      end

      it "returns time_slot_id: nil" do
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.time_slot_id).to be_nil
      end

      it "returns current_events: []" do
        result = query.status(room_id: 5, at: monday_morning)
        expect(result.current_events).to eq([])
      end
    end

    context "when at: is a String (ISO8601)" do
      let(:string_time) { "2026-06-15T08:30:00" }

      before do
        stub_time_context_with_slot
        allow(mock_grid).to receive(:for_room_cell).and_return([fake_event])
      end

      it "parses the string and resolves correctly" do
        result = query.status(room_id: 5, at: string_time)
        expect(result).to be_a(APIGeteway::Queries::RoomOccupancyNow::OccupancyResult)
        expect(result.is_occupied).to be true
      end
    end
  end

  # ---------------------------------------------------------------------------
  # #group_status — group schedule query
  # ---------------------------------------------------------------------------
  describe "#group_status" do
    context "when there is a matching event (group has class)" do
      before do
        stub_time_context_with_slot
        allow(mock_grid).to receive(:for_group_cell).and_return([fake_event])
      end

      it "returns has_class: true" do
        result = query.group_status(group_semester_id: 7, at: monday_morning)
        expect(result.has_class).to be true
      end

      it "returns current_events with the matching event" do
        result = query.group_status(group_semester_id: 7, at: monday_morning)
        expect(result.current_events).to eq([fake_event])
      end

      it "populates group_semester_id on the result" do
        result = query.group_status(group_semester_id: 7, at: monday_morning)
        expect(result.group_semester_id).to eq(7)
      end
    end

    context "when outside class hours" do
      before { stub_time_context_outside_hours }

      it "returns has_class: false without querying the grid" do
        expect(mock_grid).not_to receive(:for_group_cell)
        result = query.group_status(group_semester_id: 7, at: monday_morning)
        expect(result.has_class).to be false
      end

      it "returns current_events: []" do
        result = query.group_status(group_semester_id: 7, at: monday_morning)
        expect(result.current_events).to eq([])
      end
    end
  end

  # ---------------------------------------------------------------------------
  # Sunday wday → day_of_week: 7 (ISO)
  # ---------------------------------------------------------------------------
  describe "day_of_week resolution" do
    let(:sunday) { Time.new(2026, 6, 21, 10, 0, 0) } # wday = 0

    before do
      stub_time_context_outside_hours
    end

    it "maps Sunday (wday=0) to day_of_week: 7" do
      result = query.status(room_id: 1, at: sunday)
      expect(result.day_of_week).to eq(7)
    end
  end
end
