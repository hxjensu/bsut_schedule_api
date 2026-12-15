# frozen_string_literal: true

module Admin
  module Serializers
    module ScheduleGrid
      # Canonical schedule-grid serializer used by all five schedule endpoints
      # (by faculty, kafedra, teacher, group-semester, room).
      # Delegates to ScheduleGridRowSerializer which accepts an Array<ScheduleGridRow>.
      class Index
        def call(rows)
          Admin::Serializers::ScheduleGridRowSerializer.new(rows).serializable_hash.to_json
        end
      end
    end
  end
end
