# frozen_string_literal: true

module Admin
  module Serializers
    module ScheduleEvents
      class Index
        def call(resource)
          Admin::Serializers::ScheduleEventSerializer.new(resource).serializable_hash.to_json
        end
      end
    end
  end
end
