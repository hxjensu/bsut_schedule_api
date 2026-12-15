# frozen_string_literal: true

module Admin
  module Repos
    class RoomReservationRepo < Admin::DB::Repo
      include Deps[schedule_event_repo: "repos.schedule_event_repo"]

      # `update: :by_pk` was missing here even though `cancel` (used by the
      # existing DELETE /room_reservations/:id action) already called the
      # bare `update` method - that path was broken before this change too,
      # not just the new PATCH action added alongside it.
      commands :create, update: :by_pk

      def conflicts?(room_id:, time_slot_id:, reserved_date:, exclude_id: nil)
        # Actions pass request.params straight through (matching this codebase's
        # convention), so reserved_date arrives as a String, not a Date — coerce
        # before calling Date methods on it.
        date = reserved_date.is_a?(Date) ? reserved_date : Date.parse(reserved_date.to_s)

        return true if active_for_slot?(room_id: room_id, time_slot_id: time_slot_id, reserved_date: date, exclude_id: exclude_id)

        schedule_event_repo.any_active_for_room_day_slot?(
          room_id: room_id,
          time_slot_id: time_slot_id,
          day_of_week: date.cwday,
          date: date
        )
      end

      # Reservations and timetable placements share the same transaction-scoped
      # advisory lock. This closes the read-then-write race between a newly
      # booked room and a newly placed lesson.
      def with_placement_lock(&block)
        schedule_event_repo.with_placement_lock(&block)
      end

      def active_for_slot?(room_id:, time_slot_id:, reserved_date:, exclude_id: nil)
        scope = room_reservations
          .where(room_id: room_id, time_slot_id: time_slot_id, reserved_date: reserved_date, status: "active")
        scope = scope.exclude(id: exclude_id) if exclude_id
        scope.to_a.any?
      end

      def filtered(room_id: nil, date_from: nil, date_to: nil, page:, per_page:)
        scope = room_reservations.combine(:teacher, :room, :time_slot).where(status: "active")
        scope = scope.where(room_id: room_id) if room_id
        scope = scope.where { reserved_date >= date_from } if date_from
        scope = scope.where { reserved_date <= date_to } if date_to

        scope.order(Sequel.desc(:reserved_date)).page(page).per_page(per_page).to_a
      end

      # Self-service reads never expose another teacher's reservations and only
      # return reservations that can still be cancelled.
      def active_for_teacher(teacher_id:, date_from: nil, date_to: nil, page:, per_page:)
        scope = room_reservations.combine(:teacher, :room, :time_slot).where(teacher_id: teacher_id, status: "active")
        scope = scope.where { reserved_date >= date_from } if date_from
        scope = scope.where { reserved_date <= date_to } if date_to

        scope.order(Sequel.desc(:reserved_date)).page(page).per_page(per_page).to_a
      end

      def cancel(id)
        row = room_reservations.by_pk(id).one
        return nil unless row

        update(id, status: "cancelled")
        fetch(id)
      end

      # The ownership and active-state predicates are part of the UPDATE, rather
      # than a preceding read, so a teacher cannot cancel another reservation or
      # race a concurrent cancellation between authorization and persistence.
      def cancel_active_for_teacher(id:, teacher_id:)
        changed = room_reservations
          .where(id: id, teacher_id: teacher_id, status: "active")
          .update(status: "cancelled")
        return nil if changed.zero?

        fetch(id)
      end

      private

      # Mutation read-backs are serialized with the teacher label too. Keep
      # them on the same hydrated aggregate as the filtered index relation.
      def aggregate
        root.combine(:teacher)
      end
    end
  end
end
