# frozen_string_literal: true

class Portal::DB::Repo < APIGeteway::DB::Repo
  private

  # Shared across every portal repo: public/self-service listings only ever show
  # entities that actually appear in the class schedule.
  def schedule_presence
    @schedule_presence ||= APIGeteway::Queries::SchedulePresence.new(schedule_events)
  end
end
