# frozen_string_literal: true

module Admin
  module Serializers
    class HolidaySerializer < Admin::Serializer
      set_type :holiday

      attributes :holiday_date, :makeup_date, :name, :created_by_id, :created_at
    end
  end
end
