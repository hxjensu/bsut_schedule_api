# frozen_string_literal: true

module Admin
  module Serializers
    module WeekTypes
      class Index
        def call(resource)
          Admin::Serializers::WeekTypeSerializer.new(resource).serializable_hash.to_json
        end
      end
    end
  end
end
