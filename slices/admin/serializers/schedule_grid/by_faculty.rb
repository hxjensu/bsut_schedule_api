# frozen_string_literal: true

module Admin
  module Serializers
    module ScheduleGrid
      class ByFaculty
        def call(rows)
          Admin::Serializers::ScheduleGridRowSerializer.new(rows).serializable_hash.to_json
        end
      end
    end
  end
end
