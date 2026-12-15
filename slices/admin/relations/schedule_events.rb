# frozen_string_literal: true

module Admin
  module Relations
    class ScheduleEvents < Admin::DB::Relation
      schema :schedule_events, infer: true do 
        associations do 
          belongs_to :room
          belongs_to :week_type
          belongs_to :study_load_requirement
          belongs_to :time_slot
          has_many :event_teachers, foreign_key: :event_id
        end
      end
    end
  end
end
