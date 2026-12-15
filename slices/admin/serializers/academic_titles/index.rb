# frozen_string_literal: true

module Admin
  module Serializers
    module AcademicTitles
      class Index
        def call(resource)
          Admin::Serializers::AcademicTitleSerializer.new(resource).serializable_hash.to_json
        end
      end
    end
  end
end
