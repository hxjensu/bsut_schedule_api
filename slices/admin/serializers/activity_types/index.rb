# frozen_string_literal: true

module Admin
  module Serializers
    module ActivityTypes
      class Index
        def call(activity_type)
          
          Admin::Serializers::ActivityTypeSerializer.new(activity_type).serializable_hash.to_json
        end
      end
    end
  end
end