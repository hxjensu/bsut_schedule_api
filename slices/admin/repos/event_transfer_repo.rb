# frozen_string_literal: true

require "api_geteway/queries/schedule_occurrences"
require "set"
require "api_geteway/queries/dated_assignments"

module Admin
  module Repos
    class EventTransferRepo < Admin::DB::Repo
      commands :create, delete: :by_pk

      # These errors deliberately carry only a stable application code. Actions map
      # them to safe JSON errors; database exception messages must never reach Rails.
      MutationError = Class.new(StandardError) do
        attr_reader :code

        def initialize(code, message)
          @code = code
          super(message)
        end
      end
      Conflict = Class.new(MutationError)
      Invalid = Class.new(MutationError)
      NotFound = Class.new(MutationError)

      def for_schedule_event(schedule_event_id)
        event_transfers.where(schedule_event_id: schedule_event_id).order(Sequel.desc(:original_date)).to_a
      end

      # Validate a proposed holiday make-up as one placement, before writing the
      # holiday. The caller holds the same placement lock as timetable mutations.
      # No occurrence is written here: future timetable edits must still be resolved
      # from the source date rather than freezing a snapshot of the lessons.
      def validate_holiday_makeup!(group_semester_ids:, source_date:, destination_date:, holiday_id: nil, restoring: false)
        source_date = date!(source_date, :source_date)
        destination_date = date!(destination_date, :destination_date)
        raise Invalid.new(:destination_date, "destination date must differ") if source_date == destination_date && !restoring

        query = APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
        sources = query.for_holiday_source(group_semester_ids: group_semester_ids, date: source_date)
          .reject { |item| item.state == "cancelled" || item.status.to_s == "cancelled" }
        return 0 if sources.empty?

        ids = sources.map(&:id).uniq.sort
        events = db[:schedule_events].where(id: ids).order(:id).for_update
          .select(:id, :event_batch_id).all.to_h { |event| [event[:id].to_i, event] }
        groups = db[:student_group_semesters].where(id: sources.map(&:group_semester_id).uniq)
          .select(:id, :group_id, :semester_id).all.to_h { |group| [group[:id].to_i, group] }
        plans = sources.map do |source|
          event = events[source.id.to_i]
          group = groups[source.group_semester_id.to_i]
          raise Conflict.new(:stale_occurrence, "a source occurrence changed") unless event && group

          plan_for(event.merge(group_id: group[:group_id]), source, source_date, new_date: destination_date)
        end

        destination_ids = query.holiday_source_group_semester_ids(date: destination_date)
        db[:holidays].where(makeup_date: destination_date).select_map(:holiday_date).each do |date|
          destination_ids |= query.holiday_source_group_semester_ids(date: date)
        end
        active_destination_ids = db[:student_group_semester_periods]
          .where { start_date <= destination_date }.where { end_date >= destination_date }
          .select_map(:student_group_semester_id).to_set
        existing = occurrences_for_group_semesters(destination_ids, destination_date)
          .select do |item|
            %w[moved_in holiday_makeup].include?(item.state) || item.specific_date == destination_date ||
              active_destination_ids.include?(item.group_semester_id)
          end
          .reject do |item|
            item.state == "cancelled" || item.status.to_s == "cancelled" ||
              (holiday_id && item.state == "holiday_makeup" && item.holiday_id.to_i == holiday_id.to_i) ||
              (restoring && item.date == source_date && ids.include?(item.id.to_i))
          end
        if existing.any? { |item| ids.include?(item.id.to_i) }
          raise Conflict.new(:slot_taken, "the same lesson already has an occurrence on the make-up date")
        end
        # Different catalog rows can represent the same clock interval. Compare
        # those rows as the same slot, just as room reservations already do.
        canonical_slots = {}
        slot_ids = {}
        db[:time_slots].select(:id, :start_time, :end_time).order(:id).each do |slot|
          clock = [slot[:start_time].strftime("%H:%M:%S"), slot[:end_time].strftime("%H:%M:%S")]
          canonical_slots[slot[:id].to_i] = (slot_ids[clock] ||= slot[:id].to_i)
        end
        plans.each { |plan| plan[:time_slot_id] = canonical_slots.fetch(plan[:time_slot_id].to_i, plan[:time_slot_id].to_i) }
        existing = existing.map do |item|
          item.dup.tap { |copy| copy.time_slot_id = canonical_slots.fetch(item.time_slot_id.to_i, item.time_slot_id.to_i) }
        end
        existing_batches = db[:schedule_events].where(id: existing.map(&:id)).select_hash(:id, :event_batch_id)
        existing_by_slot = existing.group_by { |item| item.time_slot_id.to_i }
        reservations = db[:room_reservations].where(reserved_date: destination_date, status: "active")
          .select_map([:time_slot_id, :room_id]).map { |slot_id, room_id| [canonical_slots.fetch(slot_id.to_i, slot_id.to_i), room_id] }.to_set

        plans.group_by { |plan| plan[:time_slot_id] }.each do |slot_id, slot_plans|
          slot_plans.each do |plan|
            Array(existing_by_slot[slot_id]).each do |item|
              raise Conflict.new(:slot_taken, "the group already has an occurrence") if group_conflict?(plan, item)
              other = { date: item.date, time_slot_id: item.time_slot_id.to_i, group_id: item.group_id.to_i,
                        slot_key: clock_key(item.time_slot_start_time, item.time_slot_end_time),
                        subgroup_number: item.subgroup_number.to_i, event_batch_id: existing_batches[item.id.to_i],
                        subject_id: item.subject_id, activity_type_id: item.activity_type_id,
                        teacher_ids: occurrence_teacher_ids(item), room_ids: occurrence_room_ids(item) }
              next if shared_stream?(plan, other)

              if teacher_conflict?(plan, item) || room_conflict?(plan, item)
                raise Conflict.new(:slot_taken, "a teacher or room already has an occurrence")
              end
            end
            if plan[:room_ids].any? { |room_id| reservations.include?([slot_id, room_id]) }
              raise Conflict.new(:slot_taken, "a room has an active reservation")
            end
          end
          slot_plans.combination(2) { |left, right| assert_plans_do_not_conflict!(left, right) }
        end
        plans.size
      end

      # Creates a dated move or cancellation only after resolving the source against
      # the same holiday, weekday-transfer and period rules used by calendar reads.
      # The caller holds ScheduleEventRepo#with_placement_lock so the occupancy read,
      # transfer write and outbox insert share one database transaction.
      def create_for_occurrence(event_id:, attributes:)
        transaction do
          event = event_context!(event_id)
          original_date = date!(attributes[:original_date], :original_date)
          source = active_source!(event, original_date)
          type = attributes[:transfer_type].to_s

          case type
          when "cancelled"
            # A cancellation has no destination to occupy.
          when "moved"
            plan = plan_for(event, source, original_date, attributes)
            assert_destination_available!(plan, semester_ids: [event[:semester_id]], ignored: [[event[:id], original_date]])
            attributes = prepare_assignment_attributes(event, source, attributes, plan)
          else
            raise Invalid.new(:transfer_type, "transfer type is invalid")
          end

          if source.state == "holiday_makeup"
            next persist_holiday_leg(event: event, occurrence: source, attributes: attributes,
                                     created_by_id: attributes[:created_by_id], cancelled: type == "cancelled")
          elsif source.state == "moved_in"
            existing = transfer_for_source!(event, source)
            if type == "cancelled"
              changes = { cancelled_at_destination: true }
              changes[:reason] = attributes[:reason] if attributes.key?(:reason)
              event_transfers.dataset.where(id: existing[:id]).update(changes)
              next event_transfers.by_pk(existing[:id]).one
            end
            changes = attributes.slice(:new_date, :new_time_slot_id, :new_room_id, :new_subgroup_number, :reason,
                                       :new_teacher_on_kafedra_ids, :new_room_ids, :assignment_history)
            changes.delete(:new_room_id) unless attributes.key?(:new_room_id)
            event_transfers.dataset.where(id: existing[:id]).update(json_attributes(changes))
            event_transfers.by_pk(existing[:id]).one
          else
            create_transfer(attributes.merge(schedule_event_id: event[:id], original_date: original_date))
          end
        end
      end

      # Exchanges two occurrences in one transaction: each event takes over the other's
      # date, time slot and room. Orchestrating this as two client-side transfer calls
      # leaves the first one committed when the second fails, so both rows are written
      # here or neither is — `idx_schedule_events_occupancy` is not unique, so nothing
      # below the application layer would catch the half-applied state.
      def swap_occurrences(source_event_id:, source_date:, target_event_id:, target_date:, created_by_id:, reason: nil)
        transaction do
          source_event = event_context!(source_event_id)
          target_event = event_context!(target_event_id)
          source_date = date!(source_date, :source_date)
          target_date = date!(target_date, :target_date)
          source = active_source!(source_event, source_date)
          target = active_source!(target_event, target_date)
          source_original_date = %w[moved_in holiday_makeup].include?(source.state) ? source.original_date : source_date
          target_original_date = %w[moved_in holiday_makeup].include?(target.state) ? target.original_date : target_date

          source_plan = plan_for(
            source_event,
            source,
            source_original_date,
            new_date: target_date,
            new_time_slot_id: target.time_slot_id,
            new_room_id: target.room_id
          )
          target_plan = plan_for(
            target_event,
            target,
            target_original_date,
            new_date: source_date,
            new_time_slot_id: source.time_slot_id,
            new_room_id: source.room_id
          )

          ignored = [[source_event[:id], source_date], [target_event[:id], target_date]]
          semesters = [source_event[:semester_id], target_event[:semester_id]].uniq
          assert_destination_available!(source_plan, semester_ids: semesters, ignored: ignored)
          assert_destination_available!(target_plan, semester_ids: semesters, ignored: ignored)
          assert_plans_do_not_conflict!(source_plan, target_plan)

          [
            persist_swap_leg(event: source_event, occurrence: source, original_date: source_original_date,
                             new_date: target_date, new_time_slot_id: target.time_slot_id,
                             new_room_id: target.room_id, created_by_id:, reason:),
            persist_swap_leg(event: target_event, occurrence: target, original_date: target_original_date,
                             new_date: source_date, new_time_slot_id: source.time_slot_id,
                             new_room_id: source.room_id, created_by_id:, reason:)
          ]
        end
      end

      # Move several displayed occurrences together. Resolve every source and check all
      # destinations before the first write, including conflicts between planned moves.
      # A previously moved occurrence updates its existing overlay; its original date
      # remains the stable unique key for that occurrence.
      def move_batch(moves:, created_by_id:, reason: nil)
        transaction do
          contexts = moves.map { |move| move[:event_id].to_i }.uniq.sort.to_h do |event_id|
            [event_id, event_context!(event_id)]
          end
          prepared = moves.map do |move|
            event = contexts.fetch(move[:event_id].to_i)
            source_date = date!(move[:source_date], :source_date)
            target_date = date!(move[:target_date], :target_date)
            raise Invalid.new(:target_date, "target date must differ") if source_date == target_date

            source = active_source!(event, source_date)
            original_date = %w[moved_in holiday_makeup].include?(source.state) ? source.original_date : source_date
            existing = case source.state
                       when "moved_in" then transfer_for_source!(event, source)
                       when "holiday_makeup" then holiday_source_transfer!(event, source)
                       end
            plan = plan_for(event, source, original_date, new_date: target_date)
            { event:, source:, source_date:, target_date:, original_date:, existing:, plan: }
          end

          ignored = prepared.map { |item| [item[:event][:id], item[:source_date]] }
          semesters = prepared.map { |item| item[:event][:semester_id] }.uniq
          prepared.each { |item| assert_destination_available!(item[:plan], semester_ids: semesters, ignored: ignored) }
          prepared.map { |item| item[:plan] }.combination(2) do |left, right|
            assert_plans_do_not_conflict!(left, right)
          end

          prepared.map do |item|
            if item[:existing]
              attrs = { new_date: item[:target_date] }
              attrs[:reason] = reason if reason && !reason.empty?
              event_transfers.dataset.where(id: item[:existing][:id]).update(attrs)
              event_transfers.by_pk(item[:existing][:id]).one
            else
              create_transfer(
                schedule_event_id: item[:event][:id], original_date: item[:original_date],
                transfer_type: "moved", new_date: item[:target_date],
                created_by_id: created_by_id, reason: reason
              )
            end
          end
        end
      end

      # Reverting first removes the overlay inside the transaction, resolves the
      # original occurrence again, and checks its restored placement. Any rejection
      # raises and rolls the delete back, preserving the existing transfer.
      def revert(id)
        transaction do
          transfer = event_transfers.dataset.where(id: id.to_i).for_update.first
          return nil unless transfer

          event = event_context!(transfer[:schedule_event_id])
          event_transfers.dataset.where(id: transfer[:id]).delete
          holiday = db[:holidays].where(holiday_date: transfer[:original_date]).exclude(makeup_date: nil).for_update.first
          source_date = holiday ? holiday[:makeup_date] : transfer[:original_date]
          source = holiday ? active_source!(event, source_date) : resolved_source!(event, source_date)
          plan = plan_for(event, source, source_date, {})
          assert_destination_available!(plan, semester_ids: [event[:semester_id]],
                                        ignored: [[event[:id], source_date]])
          transfer
        end
      end

      private

      def persist_swap_leg(event:, occurrence:, original_date:, new_date:, new_time_slot_id:, new_room_id:, created_by_id:, reason:)
        attributes = { new_date:, new_time_slot_id:, new_room_id:, reason: }
        plan = plan_for(event, occurrence, original_date, attributes)
        attributes = prepare_assignment_attributes(event, occurrence, attributes.merge(created_by_id: created_by_id), plan)
        attributes.delete(:created_by_id)
        if occurrence.state == "holiday_makeup"
          persist_holiday_leg(event: event, occurrence: occurrence, attributes: attributes, created_by_id: created_by_id)
        elsif occurrence.state == "moved_in"
          existing = transfer_for_source!(event, occurrence)
          event_transfers.dataset.where(id: existing[:id]).update(json_attributes(attributes))
          event_transfers.by_pk(existing[:id]).one
        else
          create_transfer(attributes.merge(schedule_event_id: event[:id], original_date:,
                                            transfer_type: "moved", created_by_id:))
        end
      end

      def holiday_source_transfer!(event, occurrence)
        holiday = db[:holidays].where(id: occurrence.holiday_id, holiday_date: occurrence.original_date,
                                      makeup_date: occurrence.date).for_update.first
        raise Conflict.new(:stale_occurrence, "the holiday make-up changed") unless holiday
        return nil unless occurrence.source_transfer_id

        transfer = event_transfers.dataset.where(id: occurrence.source_transfer_id, schedule_event_id: event[:id],
                                                 transfer_type: "moved", new_date: occurrence.original_date,
                                                 cancelled_at_destination: false).for_update.first
        raise Conflict.new(:stale_occurrence, "the source transfer changed") unless transfer

        transfer
      end

      def persist_holiday_leg(event:, occurrence:, attributes:, created_by_id:, cancelled: false)
        existing = holiday_source_transfer!(event, occurrence)
        changes = attributes.slice(:new_date, :new_time_slot_id, :new_room_id, :new_subgroup_number, :reason,
                                   :new_teacher_on_kafedra_ids, :new_room_ids, :assignment_history)
        changes[:new_date] = occurrence.date if cancelled
        changes[:cancelled_at_destination] = cancelled
        if existing
          event_transfers.dataset.where(id: existing[:id]).update(json_attributes(changes))
          event_transfers.by_pk(existing[:id]).one
        else
          create_transfer(changes.merge(schedule_event_id: event[:id], original_date: occurrence.original_date,
                                         transfer_type: "moved", created_by_id: created_by_id))
        end
      end

      def event_context!(id)
        event = schedule_events.dataset.naked
          .join(:study_load_requirements, id: Sequel[:schedule_events][:load_requirement_id])
          .join(:curriculum_streams, id: Sequel[:study_load_requirements][:stream_id])
          .join(:student_group_semesters, id: Sequel[:curriculum_streams][:group_semester_id])
          .where(Sequel[:schedule_events][:id] => id.to_i)
          .select_all(:schedule_events)
          .select_append(
            Sequel[:student_group_semesters][:id].as(:group_semester_id),
            Sequel[:student_group_semesters][:group_id].as(:group_id),
            Sequel[:student_group_semesters][:semester_id].as(:semester_id)
          )
          .for_update
          .first
        raise NotFound.new(:schedule_event, "schedule event was not found") unless event

        event
      end

      def resolved_source!(event, date)
        occurrence = occurrences_for_group_semesters([event[:group_semester_id]], date)
          .find do |item|
            item.id.to_i == event[:id].to_i && item.date == date &&
              item.state == "scheduled" && item.status.to_s != "cancelled" &&
              source_in_teaching_period?(item, date)
          end
        return occurrence if occurrence

        raise Conflict.new(:stale_occurrence, "the original date is not an active occurrence")
      end

      def active_source!(event, date)
        occurrence = occurrences_for_group_semesters([event[:group_semester_id]], date)
          .find do |item|
            item.id.to_i == event[:id].to_i && item.date == date &&
              %w[scheduled moved_in holiday_makeup].include?(item.state) && item.status.to_s != "cancelled" &&
              (item.state != "scheduled" || source_in_teaching_period?(item, date))
          end
        return occurrence if occurrence

        raise Conflict.new(:stale_occurrence, "the selected date is not an active occurrence")
      end

      def transfer_for_source!(event, occurrence)
        transfer = event_transfers.dataset.where(id: occurrence.transfer_id, schedule_event_id: event[:id], transfer_type: "moved").for_update.first
        return transfer if transfer && transfer[:original_date] == occurrence.original_date

        raise Conflict.new(:stale_occurrence, "the moved occurrence has changed")
      end

      def source_in_teaching_period?(occurrence, date)
        return true if occurrence.specific_date == date

        periods = db[:student_group_semester_periods].where(student_group_semester_id: occurrence.group_semester_id)
        periods.empty? || periods.where { start_date <= date }.where { end_date >= date }.count.positive?
      end

      def plan_for(event, source, original_date, attributes)
        new_date = attributes[:new_date] ? date!(attributes[:new_date], :new_date) : original_date
        slot_id = attributes[:new_time_slot_id] || source.time_slot_id
        room_id = attributes.key?(:new_room_id) ? attributes[:new_room_id] : source.room_id
        subgroup_number = attributes.key?(:new_subgroup_number) && !attributes[:new_subgroup_number].nil? ?
          attributes[:new_subgroup_number].to_i : source.subgroup_number.to_i
        validate_subgroup!(event, subgroup_number) if attributes.key?(:new_subgroup_number) && !attributes[:new_subgroup_number].nil?
        validate_time_slot!(slot_id) if attributes[:new_time_slot_id]
        validate_room!(room_id) if attributes[:new_room_id]

        rooms = if attributes.key?(:new_room_ids)
                  validate_assignment_ids!(attributes[:new_room_ids], :new_room_ids, minimum: 0)
                else
                  [room_id, *Array(source.additional_rooms).map { |room| room_value(room, "id") }]
                    .compact.map(&:to_i).reject(&:zero?).uniq
                end
        rooms.each { |id| validate_room!(id) }
        teachers = if attributes.key?(:new_teacher_on_kafedra_ids)
                     memberships = validate_assignment_ids!(attributes[:new_teacher_on_kafedra_ids], :new_teacher_on_kafedra_ids, minimum: 0)
                     rows = assignment_query.teachers(ids: memberships)
                     unless rows.length == memberships.length && rows.map { |row| row["id"] }.uniq.length == rows.length
                       raise Invalid.new(:new_teacher_on_kafedra_ids, "teacher memberships are invalid or duplicate the same person")
                     end
                     rows.map { |row| row["id"].to_i }
                   else
                     occurrence_teacher_ids(source)
                   end

        {
          event_id: event[:id].to_i,
          original_date: original_date,
          date: new_date,
          time_slot_id: slot_id.to_i,
          slot_key: db[:time_slots].where(id: slot_id.to_i).first.then { |slot| clock_key(slot[:start_time], slot[:end_time]) },
          room_ids: rooms,
          group_id: event[:group_id].to_i,
          event_batch_id: event[:event_batch_id],
          subject_id: source.subject_id,
          activity_type_id: source.activity_type_id,
          subgroup_number:,
          teacher_ids: teachers
        }
      end

      def validate_assignment_ids!(value, field, minimum:)
        unless value.is_a?(Array) && value.length.between?(minimum, 2) &&
               value.all? { |id| id.to_s.match?(/\A[1-9][0-9]*\z/) } && value.map(&:to_i).uniq.length == value.length
          raise Invalid.new(field, "assignment identifiers are invalid")
        end
        value.map(&:to_i)
      end

      def assignment_query
        @assignment_query ||= APIGeteway::Queries::DatedAssignments.new(schedule_events)
      end

      def prepare_assignment_attributes(event, source, attributes, plan)
        attributes = attributes.dup
        attributes[:new_teacher_on_kafedra_ids] = attributes[:new_teacher_on_kafedra_ids].map(&:to_i) if attributes.key?(:new_teacher_on_kafedra_ids)
        if attributes.key?(:new_room_ids) || attributes.key?(:new_room_id)
          attributes[:new_room_ids] = plan[:room_ids]
          attributes[:new_room_id] = plan[:room_ids].first
        end
        before_teachers = Array(source.teachers)
        after_teachers = attributes.key?(:new_teacher_on_kafedra_ids) ? assignment_query.teachers(ids: attributes[:new_teacher_on_kafedra_ids]) : before_teachers
        changed = occurrence_teacher_ids(source).sort != plan[:teacher_ids].sort || occurrence_room_ids(source) != plan[:room_ids]
        return attributes unless changed

        existing_id = source.transfer_id || source.source_transfer_id
        history = existing_id ? APIGeteway::Queries::DatedAssignments.array(db[:event_transfers].where(id: existing_id, schedule_event_id: event[:id]).get(:assignment_history)) : []
        teacher_labels = ->(rows) { rows.map { |row| %w[last_name first_name middle_name].map { |key| room_value(row, key) }.compact.join(" ") } }
        room_labels = ->(ids) { assignment_query.rooms(ids: ids).map { |room| [room["number"], room["name"]].compact.reject(&:empty?).join(" · ") } }
        attributes[:assignment_history] = [*history, {
          "at" => Time.now.utc.iso8601, "date" => plan[:date].iso8601, "account_id" => attributes[:created_by_id],
          "teachers_before" => teacher_labels.call(before_teachers), "teachers_after" => teacher_labels.call(after_teachers),
          "rooms_before" => room_labels.call(occurrence_room_ids(source)), "rooms_after" => room_labels.call(plan[:room_ids])
        }]
        attributes
      end

      def json_attributes(attributes)
        attributes.dup.tap do |values|
          %i[new_teacher_on_kafedra_ids new_room_ids assignment_history].each do |key|
            values[key] = Sequel.lit("?::jsonb", JSON.generate(values[key])) if values.key?(key)
          end
        end
      end

      def create_transfer(attributes)
        id = event_transfers.dataset.insert(writable(json_attributes(attributes)))
        event_transfers.by_pk(id).one
      end

      def validate_subgroup!(event, subgroup_number)
        base = event[:subgroup_number].to_i
        allowed = base.zero? ? [0] : [1, 2]
        return if allowed.include?(subgroup_number)

        raise Invalid.new(:new_subgroup_number, "subgroup is not available for this lesson")
      end

      def assert_destination_available!(plan, semester_ids:, ignored: [])
        occurrences = occurrences_for_semesters(semester_ids, plan[:date]).reject do |item|
          item.state == "cancelled" || item.status.to_s == "cancelled" ||
            ignored.any? { |event_id, date| item.id.to_i == event_id.to_i && item.date == date }
        end

        if occurrences.any? { |item| group_conflict?(plan, item) }
          raise Conflict.new(:slot_taken, "the group already has an occurrence at that date and time")
        end

        batch_ids = if plan[:event_batch_id]
                      db[:schedule_events].where(id: occurrences.map(&:id)).select_hash(:id, :event_batch_id)
                    else
                      {}
                    end
        other_lessons = occurrences.reject do |item|
          shared_stream?(plan, {
            date: item.date, time_slot_id: item.time_slot_id.to_i, group_id: item.group_id.to_i,
            slot_key: clock_key(item.time_slot_start_time, item.time_slot_end_time),
            subgroup_number: item.subgroup_number.to_i, event_batch_id: batch_ids[item.id.to_i],
            subject_id: item.subject_id, activity_type_id: item.activity_type_id,
            teacher_ids: occurrence_teacher_ids(item), room_ids: occurrence_room_ids(item)
          })
        end

        if other_lessons.any? { |item| teacher_conflict?(plan, item) }
          raise Conflict.new(:slot_taken, "an assigned teacher already has an occurrence at that date and time")
        end

        if other_lessons.any? { |item| room_conflict?(plan, item) }
          raise Conflict.new(:slot_taken, "a selected room already has an occurrence at that date and time")
        end

        return if plan[:room_ids].empty?
        return unless db[:room_reservations]
          .where(room_id: plan[:room_ids], time_slot_id: equivalent_slot_ids(plan), reserved_date: plan[:date], status: "active")
          .first

        raise Conflict.new(:slot_taken, "a selected room has an active reservation at that date and time")
      end

      def assert_plans_do_not_conflict!(left, right)
        return unless left[:date] == right[:date] && same_plan_slot?(left, right)
        return if shared_stream?(left, right)
        return unless plans_share_group?(left, right) ||
                      (left[:teacher_ids] & right[:teacher_ids]).any? ||
                      (left[:room_ids] & right[:room_ids]).any?

        raise Conflict.new(:slot_taken, "the swapped occurrences would overlap")
      end

      # Sibling group rows in one scheduled stream describe the same physical
      # lesson. Only share resources when every assignment still matches.
      def shared_stream?(left, right)
        left[:event_batch_id] && left[:event_batch_id] == right[:event_batch_id] &&
          left[:date] == right[:date] && same_plan_slot?(left, right) &&
          left[:group_id].to_i != right[:group_id].to_i &&
          left[:subgroup_number].to_i.zero? && right[:subgroup_number].to_i.zero? &&
          left[:subject_id] == right[:subject_id] && left[:activity_type_id] == right[:activity_type_id] &&
          Array(left[:teacher_ids]).sort == Array(right[:teacher_ids]).sort &&
          Array(left[:room_ids]).sort == Array(right[:room_ids]).sort
      end

      def group_conflict?(plan, occurrence)
        return false unless occurrence.date == plan[:date] && same_occurrence_slot?(plan, occurrence)
        return false unless occurrence.group_id.to_i == plan[:group_id]

        plan[:subgroup_number].zero? || occurrence.subgroup_number.to_i.zero? ||
          occurrence.subgroup_number.to_i == plan[:subgroup_number]
      end

      def teacher_conflict?(plan, occurrence)
        occurrence.date == plan[:date] && same_occurrence_slot?(plan, occurrence) &&
          (plan[:teacher_ids] & occurrence_teacher_ids(occurrence)).any?
      end

      def room_conflict?(plan, occurrence)
        occurrence.date == plan[:date] && same_occurrence_slot?(plan, occurrence) &&
          (plan[:room_ids] & occurrence_room_ids(occurrence)).any?
      end

      def plans_share_group?(left, right)
        return false unless left[:group_id] == right[:group_id]

        left[:subgroup_number].zero? || right[:subgroup_number].zero? ||
          left[:subgroup_number] == right[:subgroup_number]
      end

      def clock_key(start_time, end_time)
        [start_time.strftime("%H:%M:%S"), end_time.strftime("%H:%M:%S")]
      end

      def same_plan_slot?(left, right)
        left[:time_slot_id].to_i == right[:time_slot_id].to_i ||
          (left[:slot_key] && left[:slot_key] == right[:slot_key])
      end

      def same_occurrence_slot?(plan, occurrence)
        plan[:time_slot_id] == occurrence.time_slot_id.to_i ||
          plan[:slot_key] == clock_key(occurrence.time_slot_start_time, occurrence.time_slot_end_time)
      end

      def equivalent_slot_ids(plan)
        db[:time_slots].where(Sequel.lit("start_time::time = ?::time AND end_time::time = ?::time", *plan[:slot_key])).select_map(:id)
      end

      def occurrences_for_semesters(semester_ids, date)
        # Dated lessons can share teachers and rooms across overlapping semesters.
        # Include group-semesters whose configured teaching period covers the date,
        # in addition to the source semesters (which may not have periods set up).
        active_group_semester_ids = db[:student_group_semester_periods]
          .where { start_date <= date }
          .where { end_date >= date }
          .select_map(:student_group_semester_id)
        group_semester_ids = db[:student_group_semesters]
          .where(semester_id: Array(semester_ids).compact.map(&:to_i))
          .select_map(:id)
        query = APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
        dated_ids = query.holiday_source_group_semester_ids(date: date)
        db[:holidays].where(makeup_date: date).select_map(:holiday_date).each do |source|
          dated_ids |= query.holiday_source_group_semester_ids(date: source)
        end
        configured = db[:student_group_semester_periods].select_map(:student_group_semester_id).to_set
        active = active_group_semester_ids.to_set
        occurrences_for_group_semesters((group_semester_ids + active_group_semester_ids + dated_ids).uniq, date).select do |occurrence|
          %w[moved_in holiday_makeup].include?(occurrence.state) || occurrence.specific_date == date ||
            active.include?(occurrence.group_semester_id) || !configured.include?(occurrence.group_semester_id)
        end
      end

      def occurrences_for_group_semesters(group_semester_ids, date)
        return [] if group_semester_ids.empty?

        APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
          .for_group_semesters(group_semester_ids: group_semester_ids, anchor: date, weeks: 1)
          .occurrences
          .select { |occurrence| occurrence.date == date }
      end

      def occurrence_teacher_ids(occurrence)
        Array(occurrence.teachers).map { |teacher| room_value(teacher, "id") }
          .compact.map(&:to_i).reject(&:zero?).uniq
      end

      def occurrence_room_ids(occurrence)
        [occurrence.room_id, *Array(occurrence.additional_rooms).map { |room| room_value(room, "id") }]
          .compact.map(&:to_i).reject(&:zero?).uniq
      end

      def validate_time_slot!(id)
        return if id.to_i.positive? && db[:time_slots].where(id: id.to_i).first

        raise Invalid.new(:new_time_slot_id, "time slot was not found")
      end

      def validate_room!(id)
        return if id.to_i.positive? && db[:rooms].where(id: id.to_i).first

        raise Invalid.new(:new_room_id, "room was not found")
      end

      def date!(value, field)
        value.is_a?(Date) ? value : Date.parse(value.to_s)
      rescue ArgumentError, TypeError
        raise Invalid.new(field, "date is invalid")
      end

      def room_value(value, key)
        value.respond_to?(:[]) ? (value[key] || value[key.to_sym]) : nil
      end

      def db
        @db ||= event_transfers.dataset.naked.db
      end
    end
  end
end
