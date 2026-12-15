# frozen_string_literal: true

module Admin
  module Serializers
    class RoomReservationSerializer < Admin::Serializer
      set_type :room_reservation

      attributes :room_id, :teacher_id, :reserved_date, :time_slot_id,
                 :purpose, :status, :created_by_id, :created_at

      attribute :teacher_name do |reservation|
        teacher = reservation.teacher
        [teacher.last_name, teacher.first_name, teacher.middle_name].compact.reject(&:blank?).join(" ").presence || (teacher.name if teacher.respond_to?(:name))
      end

      attribute :room_label do |reservation|
        room = reservation.room if reservation.respond_to?(:room)
        [room&.number, room&.name].compact.reject(&:blank?).join(" · ").presence
      end

      attribute :time_slot_label do |reservation|
        slot = reservation.time_slot if reservation.respond_to?(:time_slot)
        [slot&.start_time, slot&.end_time].compact.reject(&:blank?).join("–").presence
      end
    end
  end
end
