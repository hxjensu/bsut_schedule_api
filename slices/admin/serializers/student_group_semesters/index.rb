# frozen_string_literal: true

module Admin
  module Serializers
    module StudentGroupSemesters
      class Index
        def call(resource)
          Admin::Serializers::StudentGroupSemesterSerializer.new(resource).serializable_hash.to_json
        end
      end
    end
  end
end
