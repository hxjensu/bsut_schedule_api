# frozen_string_literal: true

module Admin
  module Repos
    class HolidayRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      include Deps[transfer_repo: "repos.event_transfer_repo", event_repo: "repos.schedule_event_repo"]

      def all_recent(page:, per_page:)
        holidays.order(:holiday_date).page(page).per_page(per_page).to_a
      end

      def in_range(from:, to:)
        raise ArgumentError, "invalid date range" if to < from || (to - from).to_i > 366

        holidays.where(holiday_date: from..to).order(:holiday_date).to_a
      end

      # Caller holds the timetable placement lock. Check all configured make-ups
      # against the current timetable, including writes made in this transaction.
      def validate_makeups!
        database = holidays.dataset.naked.db
        database[:holidays].exclude(makeup_date: nil).order(:holiday_date).all.each do |holiday|
          source = holiday[:holiday_date]
          destination = holiday[:makeup_date]
          if database[:holidays].where(holiday_date: destination).first
            raise Admin::Repos::EventTransferRepo::Conflict.new(:holiday_destination, "the make-up date is nonworking")
          end

          ids = makeup_source_group_semester_ids(source)
          transfer_repo.validate_holiday_makeup!(group_semester_ids: ids, source_date: source,
                                                 destination_date: destination, holiday_id: holiday[:id])
        end
      end

      def create_checked!(attributes)
        event_repo.with_placement_lock do
          create(writable(attributes))
        end
      end

      # Removing a holiday restores its original lessons. Validate that restored
      # placement in the same transaction so an intervening reservation cannot
      # turn a previously free day into a conflict.
      def delete_checked!(id)
        event_repo.with_placement_lock do
          record = holidays.dataset.naked.where(id: id.to_i).for_update.first
          next nil unless record

          deleted = delete(id)
          source = record[:holiday_date]
          transfer_repo.validate_holiday_makeup!(group_semester_ids: makeup_source_group_semester_ids(source),
                                                 source_date: source, destination_date: source, restoring: true)
          deleted
        end
      end

      def update_checked!(id, attributes)
        event_repo.with_placement_lock do
          record = holidays.dataset.naked.where(id: id.to_i).for_update.first
          next nil unless record

          updated = update(id, writable(attributes))
          if record[:holiday_date] != attributes[:holiday_date]
            source = record[:holiday_date]
            transfer_repo.validate_holiday_makeup!(group_semester_ids: makeup_source_group_semester_ids(source),
                                                   source_date: source, destination_date: source, restoring: true)
          end
          updated
        end
      end

      # Share the same source scope as public, room and administrator reads.
      def makeup_source_group_semester_ids(date)
        APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
          .holiday_source_group_semester_ids(date: date)
      end
    end
  end
end
