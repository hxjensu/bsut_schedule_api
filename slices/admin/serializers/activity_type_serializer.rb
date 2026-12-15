# frozen_string_literal: true

require "jsonapi/serializer"

module Admin
  module Serializers
    class ActivityTypeSerializer < Admin::Serializer
      set_type :activity_type
      
      attributes :name, :short_name
    end
  end
end