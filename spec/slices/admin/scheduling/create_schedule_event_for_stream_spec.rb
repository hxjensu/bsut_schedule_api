# frozen_string_literal: true

require_relative "../../../../slices/admin/scheduling/values/recommendation"

# We test the operation in isolation using doubles for all injected deps.
# This exercises the TOCTOU guard, subgroup_number propagation, and event_teachers creation.

RSpec.describe Admin::Scheduling::CreateScheduleEventForStream do
  subject(:operation) do
    described_class.new(
      se_repo: se_repo,
      et_repo: et_repo,
      event_room_repo: event_room_repo,
      assignments: assignments,
      notify:  notify,
      rooms:   rooms_rel,
      teachers: teachers_rel,
      groups: groups_rel,
      requirements: requirements_repo,
      week_types: week_types_rel,
      hours_calculator: hours_calculator
    )
  end

  let(:se_repo)   { double("se_repo") }
  let(:et_repo)   { double("et_repo") }
  let(:event_room_repo) { double("event_room_repo") }
  let(:assignments) { double("assignments") }
  let(:notify)    { double("notify") }
  let(:rooms_rel) { double("rooms_rel") }
  let(:teachers_rel) { double("teachers_rel") }
  let(:groups_rel) { double("groups_rel") }
  let(:requirements_repo) { double("requirements_repo") }
  let(:week_types_rel) { double("week_types_rel") }
  let(:hours_calculator) { double("hours_calculator") }
  let(:student_group_semester) { double("group semester", id: 20, group_id: 30, semester_id: 3, students_now: 12) }
  let(:requirement_record) do
    double("requirement", curriculum_stream: double("stream", student_group_semester: student_group_semester),
          hours_per_event: 2, hours_assigned: 100)
  end
  let(:assignment_refs) { [double("teacher assignment", teacher_on_kafedra_id: 7), double("teacher assignment", teacher_on_kafedra_id: 8)] }
  let(:created_event) { double("event", id: 99) }

  let(:base_recommendation_attrs) do
    {
      score:                    0.9,
      day_of_week:              2,
      time_slot_id:             5,
      call_number:              3,
      week_type_id:             1,
      week_type_code:           "both",
      room_id:                  10,
      teacher_on_kafedra_ids:   [7, 8],
      group_semester_ids:       [20],
      load_requirement_ids:     [100, 101],
      pair_event_id:            nil,
      is_day_edge:              false,
      week_type_recommendation: :both,
      subgroup_number:          0
    }
  end

  def build_recommendation(**overrides)
    Admin::Scheduling::Values::Recommendation.new(**base_recommendation_attrs.merge(overrides))
  end

  before do
    # Default: room is free (no conflict)
    allow(rooms_rel).to receive(:has_occupied?).and_return(false)
    # Default: transaction just yields
    allow(se_repo).to receive(:transaction) { |&b| b.call }
    # The placement lock encloses the transaction and all occupancy checks/writes.
    allow(se_repo).to receive(:with_placement_lock) { |&b| b.call }
    allow(se_repo).to receive(:event_breakdown_for).and_return({ 100 => {}, 101 => {} })
    allow(se_repo).to receive(:create).and_return(created_event)
    allow(se_repo).to receive(:fetch).and_return(created_event)
    allow(et_repo).to receive(:create)
    allow(event_room_repo).to receive(:replace_for_event)
    allow(assignments).to receive(:for_requirements).and_return({ 100 => assignment_refs, 101 => assignment_refs })
    allow(rooms_rel).to receive(:about).and_return(double("room"))
    allow(rooms_rel).to receive(:capacities_for).and_return({ 10 => nil, 42 => nil })
    allow(rooms_rel).to receive(:reservation_conflict?).and_return(false)
    allow(teachers_rel).to receive(:has_occupied?).and_return(false)
    allow(groups_rel).to receive(:has_occupied?).and_return(false)
    allow(requirements_repo).to receive(:by_pk_with_stream).and_return([requirement_record])
    allow(week_types_rel).to receive(:by_pk).and_return([{ code: "all" }])
    allow(hours_calculator).to receive(:control_sum_after_event).and_return(2)
    allow(notify).to receive(:semester_id_for).and_return(3)
    allow(notify).to receive(:enqueue_for)
  end

  describe "happy path — whole-group event" do
    let(:recommendation) { build_recommendation(subgroup_number: 0) }

    it "creates one schedule_event per load_requirement_id" do
      expect(se_repo).to receive(:create).twice.and_return(created_event)
      operation.call(recommendation: recommendation)
    end

    it "creates event_teachers for each tok_id × each event" do
      expect(et_repo).to receive(:create).with(event_id: 99, teacher_on_kafedra_id: 7).twice
      expect(et_repo).to receive(:create).with(event_id: 99, teacher_on_kafedra_id: 8).twice
      operation.call(recommendation: recommendation)
    end

    it "passes subgroup_number: 0 to se_repo.create" do
      expect(se_repo).to receive(:create).with(hash_including(subgroup_number: 0)).twice
        .and_return(created_event)
      operation.call(recommendation: recommendation)
    end

    it "enqueues outbox notifications" do
      expect(notify).to receive(:enqueue_for).with(hash_including(load_requirement_id: 100))
      expect(notify).to receive(:enqueue_for).with(hash_including(load_requirement_id: 101))
      operation.call(recommendation: recommendation)
    end

    it "returns Success with the created events" do
      result = operation.call(recommendation: recommendation)
      expect(result).to be_success
      expect(result.value!).to eq([created_event, created_event])
    end
  end

  describe "lab sub-group — subgroup_number: 1" do
    let(:recommendation) { build_recommendation(subgroup_number: 1) }

    it "passes subgroup_number: 1 to se_repo.create" do
      expect(se_repo).to receive(:create).with(hash_including(subgroup_number: 1)).twice
        .and_return(created_event)
      operation.call(recommendation: recommendation)
    end
  end

  describe "TOCTOU guard — room is taken inside transaction" do
    it "performs the final occupancy check and writes inside the placement lock" do
      expect(se_repo).to receive(:with_placement_lock).once.and_yield

      operation.call(recommendation: build_recommendation)
    end

    it "returns Failure(:slot_taken) when the room is occupied at accept time" do
      allow(rooms_rel).to receive(:has_occupied?).and_return(true)
      # se_repo.create should NOT be called
      expect(se_repo).not_to receive(:create)

      result = operation.call(recommendation: build_recommendation)
      expect(result).to be_failure
      expect(result.failure.first).to eq(:slot_taken)
    end

    it "returns a safe slot-conflict message without internal room details" do
      allow(rooms_rel).to receive(:has_occupied?).and_return(true)
      result = operation.call(recommendation: build_recommendation)
      expect(result.failure.last).to eq("The selected timetable slot is no longer available")
    end

    it "checks the correct room/slot/week_type coordinates" do
      rec = build_recommendation(room_id: 42, day_of_week: 3, time_slot_id: 7, week_type_id: 2)
      expect(rooms_rel).to receive(:has_occupied?).with(
        room_id:       42,
        week_type_id:  2,
        day_of_week:   3,
        time_slot_id:  7,
        semester_id:   3,
        specific_date: nil
      ).and_return(false)
      allow(se_repo).to receive(:create).and_return(created_event)
      operation.call(recommendation: rec)
    end
  end

  describe "unexpected error handling" do
    it "returns Failure(:schedule_event_create_failed) on unhandled StandardError" do
      allow(se_repo).to receive(:create).and_raise(StandardError, "db connection lost")
      result = operation.call(recommendation: build_recommendation)
      expect(result).to be_failure
      expect(result.failure.first).to eq(:schedule_event_create_failed)
      # The raw exception message is deliberately not leaked to the API response
      # (logged instead) — see commit aa17810.
      expect(result.failure.last).to include("request could not be processed")
    end
  end

  describe "no room assigned" do
    let(:recommendation) { build_recommendation(room_id: nil) }

    it "does not check room occupancy" do
      expect(rooms_rel).not_to receive(:has_occupied?)
      operation.call(recommendation: recommendation)
    end

    it "creates the events with room_id: nil" do
      expect(se_repo).to receive(:create).with(hash_including(room_id: nil)).twice.and_return(created_event)
      operation.call(recommendation: recommendation)
    end
  end

  describe "batch id" do
    let(:recommendation) { build_recommendation }

    it "stamps every created row in the same call with the same event_batch_id" do
      captured = []
      allow(se_repo).to receive(:create) { |attrs| captured << attrs[:event_batch_id]; created_event }
      operation.call(recommendation: recommendation)
      expect(captured.size).to eq(2)
      expect(captured.uniq.size).to eq(1)
      expect(captured.first).to be_a(String)
    end

    it "uses a different batch id across two separate calls" do
      first_batch = nil
      allow(se_repo).to receive(:create) { |attrs| first_batch ||= attrs[:event_batch_id]; created_event }
      operation.call(recommendation: recommendation)
      second_batch = nil
      allow(se_repo).to receive(:create) { |attrs| second_batch ||= attrs[:event_batch_id]; created_event }
      operation.call(recommendation: recommendation)
      expect(first_batch).not_to eq(second_batch)
    end
  end
end
