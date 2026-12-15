# frozen_string_literal: true

module Admin
  module Serializers
    module Teachers
      class Index
        def call(teachers)
          options = { include: [:post, :academic_degree, :academic_title] }
          
          Admin::Serializers::TeacherSerializer.new(teachers, options).serializable_hash.to_json
        end
      end
    end
  end
end