# frozen_string_literal: true

module Admin
  module Serializers
    module StudentGroups
      class Index
        def call(student_groups)
          options = { include: [:speciality] }
          
          Admin::Serializers::StudentGroupSerializer.new(student_groups, options).serializable_hash.to_json
        end
      end
    end
  end
end