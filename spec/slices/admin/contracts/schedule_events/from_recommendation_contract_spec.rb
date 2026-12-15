# frozen_string_literal: true

require_relative "../../../../../slices/admin/contracts/schedule_events/from_recommendation_contract"

RSpec.describe Admin::Contracts::ScheduleEvents::FromRecommendationContract do
  subject(:contract) { described_class.new }

  def base_params(overrides = {})
    { recommendation: {
      day_of_week: 1, time_slot_id: 2, call_number: 1, week_type_id: 3,
      week_type_code: "both", teacher_on_kafedra_ids: [], load_requirement_ids: [10]
    }.merge(overrides) }
  end

  it "accepts a recommendation with room_id omitted" do
    result = contract.call(base_params)
    expect(result.errors.to_h).not_to have_key(:recommendation)
  end

  it "accepts room_id: nil explicitly" do
    result = contract.call(base_params(room_id: nil))
    expect(result.errors.to_h.dig(:recommendation, :room_id)).to be_nil
  end
end
