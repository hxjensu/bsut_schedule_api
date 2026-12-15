# frozen_string_literal: true

module Admin
  module Serializers
    class WeekTypeSerializer < Admin::Serializer
      set_type :week_type
      
      attributes :name
      attributes :code
    end
  end
end