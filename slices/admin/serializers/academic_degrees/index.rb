# frozen_string_literal: true

module Admin
  module Serializers
    module AcademicDegrees
      class Index
        def call(resource)
          Admin::Serializers::AcademicDegreeSerializer.new(resource).serializable_hash.to_json
        end
      end
    end
  end
end
