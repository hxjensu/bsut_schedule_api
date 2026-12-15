# frozen_string_literal: true

module Admin
  module Serializers
    module StudyingGroups
      class BySemester
        def call(groups)
          Admin::Serializers::StudyingGroupSerializer.new(groups).serializable_hash.to_json
        end
      end
    end
  end
end
