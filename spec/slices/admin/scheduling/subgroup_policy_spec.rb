# frozen_string_literal: true

require_relative "../../../../slices/admin/scheduling/subgroup_policy"

RSpec.describe Admin::Scheduling::SubgroupPolicy do
  subject(:policy) { described_class.new }

  let(:lab_code)  { "LAB" }
  let(:threshold) { 18 }

  def call(activity_short_name:, students_now:)
    policy.call(activity_short_name: activity_short_name, students_now: students_now,
                lab_code: lab_code, threshold: threshold)
  end

  describe "#call — whole-group result [0]" do
    it "returns [0] for a non-lab activity regardless of student count" do
      expect(call(activity_short_name: "LECT", students_now: 30)).to eq([0])
    end

    it "returns [0] for a lab with students_now exactly at threshold (not above)" do
      expect(call(activity_short_name: "LAB", students_now: 18)).to eq([0])
    end

    it "returns [0] for a lab with students_now below threshold" do
      expect(call(activity_short_name: "LAB", students_now: 10)).to eq([0])
    end

    it "returns [0] for a lab with nil students_now (treated as 0)" do
      expect(call(activity_short_name: "LAB", students_now: nil)).to eq([0])
    end

    it "returns [0] when activity_short_name is nil" do
      expect(call(activity_short_name: nil, students_now: 30)).to eq([0])
    end

    it "returns [0] for PRACT activity even with large group" do
      expect(call(activity_short_name: "PRACT", students_now: 50)).to eq([0])
    end
  end

  describe "#call — split result [1, 2]" do
    it "returns [1, 2] for a LAB with students_now above threshold" do
      expect(call(activity_short_name: "LAB", students_now: 19)).to eq([1, 2])
    end

    it "returns [1, 2] for a large group well above threshold" do
      expect(call(activity_short_name: "LAB", students_now: 40)).to eq([1, 2])
    end

    it "is case-insensitive for the activity short_name" do
      expect(call(activity_short_name: "lab", students_now: 25)).to eq([1, 2])
      expect(call(activity_short_name: "Lab", students_now: 25)).to eq([1, 2])
    end
  end

  describe "threshold override per request" do
    it "splits when students_now exceeds a custom lower threshold" do
      result = policy.call(activity_short_name: "LAB", students_now: 12,
                           lab_code: "LAB", threshold: 10)
      expect(result).to eq([1, 2])
    end

    it "does NOT split when students_now is at or below a custom higher threshold" do
      result = policy.call(activity_short_name: "LAB", students_now: 18,
                           lab_code: "LAB", threshold: 20)
      expect(result).to eq([0])
    end
  end

  describe "custom lab_code" do
    it "uses the provided lab_code for matching, not the default" do
      result = policy.call(activity_short_name: "ЛАБ", students_now: 25,
                           lab_code: "ЛАБ", threshold: 18)
      expect(result).to eq([1, 2])
    end

    it "does not match LAB when lab_code is something else" do
      result = policy.call(activity_short_name: "LAB", students_now: 25,
                           lab_code: "PRACT", threshold: 18)
      expect(result).to eq([0])
    end
  end
end
