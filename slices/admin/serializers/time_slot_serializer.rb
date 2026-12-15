# frozen_string_literal: true

module Admin
  module Serializers
    class TimeSlotSerializer < Admin::Serializer
      set_type :time_slot
      
      attributes :call_number
      attributes :start_time
      attributes :end_time
    end
  end
end