# frozen_string_literal: true

class Portal::Serializers::StudyingGroups::BySemester
  def call(groups)
    Portal::Serializers::StudyingGroupSerializer.new(groups).serializable_hash.to_json
  end
end
