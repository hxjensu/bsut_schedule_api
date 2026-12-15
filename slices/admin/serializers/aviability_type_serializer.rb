# frozen_string_literal: true

module Admin
  module Serializers
    class AviabilityTypeSerializer < Admin::Serializer
      set_type :aviability_type
      
      attributes :name
    end
  end
end