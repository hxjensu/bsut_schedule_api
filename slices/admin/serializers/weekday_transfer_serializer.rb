# frozen_string_literal: true

module Admin
  module Serializers
    class WeekdayTransferSerializer < Admin::Serializer
      set_type :weekday_transfer

      attributes :transfer_date, :follows_weekday, :student_group_id,
                 :reason, :created_by_id, :created_at
    end
  end
end
