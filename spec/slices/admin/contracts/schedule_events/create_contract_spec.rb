# frozen_string_literal: true

require_relative "../../../../../slices/admin/contracts/schedule_events/create_contract"

RSpec.describe Admin::Contracts::ScheduleEvents::CreateContract do
  subject(:contract) { described_class.new }

  def base_params(overrides = {})
    { schedule_event: {
      load_requirement_id: 1, time_slot_id: 2, week_type_id: 3,
      status: "scheduled", day_of_week: 1
    }.merge(overrides) }
  end

  it "accepts a request with room_id omitted" do
    result = contract.call(base_params)
    expect(result.errors.to_h).not_to have_key(:schedule_event)
  end

  it "accepts room_id: nil explicitly" do
    result = contract.call(base_params(room_id: nil))
    expect(result.errors.to_h.dig(:schedule_event, :room_id)).to be_nil
  end

  it "still rejects a non-integer room_id" do
    result = contract.call(base_params(room_id: "not-a-number"))
    expect(result.errors.to_h.dig(:schedule_event, :room_id)).not_to be_nil
  end
end
