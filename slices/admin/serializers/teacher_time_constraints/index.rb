# frozen_string_literal: true

module Admin
  module Serializers
    module TeacherTimeConstraints
      class Index
        def call(resource)
          Admin::Serializers::TeacherTimeConstraintSerializer.new(resource).serializable_hash.to_json
        end
      end
    end
  end
end
