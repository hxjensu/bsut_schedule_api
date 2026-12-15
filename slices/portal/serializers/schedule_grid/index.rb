# frozen_string_literal: true

class Portal::Serializers::ScheduleGrid::Index
  def call(rows)
    Portal::Serializers::ScheduleGridRowSerializer.new(rows).serializable_hash.to_json
  end
end
