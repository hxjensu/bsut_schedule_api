# frozen_string_literal: true

module Admin
  module Relations
    class ScheduleGenerationRuns < Admin::DB::Relation
      schema :schedule_generation_runs, infer: true
    end
  end
end
