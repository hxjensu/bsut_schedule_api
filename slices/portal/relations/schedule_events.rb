# frozen_string_literal: true

module Portal
  module Relations
    class ScheduleEvents < Portal::DB::Relation
      schema :schedule_events, infer: true
      auto_struct true
    end
  end
end
