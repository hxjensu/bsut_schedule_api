# frozen_string_literal: true

module Admin
  module Scheduling
    # Accept-side Operation: creates schedule_events for the primary requirement and all
    # stream-sibling requirements listed in a Recommendation value object.
    # All writes happen in a single DB transaction.
    # Outbox notification is enqueued inside the transaction for atomicity.
    #
    # Re-check resource availability in the owning semester before writing.
    # The shared placement lock serializes acceptance with timetable edits.
    class CreateScheduleEventForStream < Admin::Operation
      include Deps[
        se_repo:       "repos.schedule_event_repo",
        et_repo:       "repos.event_teacher_repo",
        event_room_repo: "repos.event_room_repo",
        assignments: "repos.teaching_assignment_repo",
        notify:        "scheduling.notify_schedule_changed",
        rooms:         "relations.rooms",
        teachers:      "relations.teachers",
        groups:        "relations.student_groups",
        requirements:  "repos.study_load_requirement_repo",
        week_types:    "relations.week_types",
        hours_calculator: "scheduling.hours_calculator"
      ]
      include Dry::Monads[:result]

      # @param recommendation [Admin::Scheduling::Values::Recommendation]
      # @return Success(Array<schedule_event ROM objects>) | Failure([code, message])
      def call(recommendation:)
        created = se_repo.with_placement_lock do
          raise ArgumentError, "Invalid stream assignments" unless valid_assignments?(recommendation)
          raise HoursExceededError if exceeds_hours?(recommendation)
          raise RoomCapacityError if insufficient_room_capacity?(recommendation)
          raise SlotTakenError, "The selected timetable slot is no longer available" if resources_taken?(recommendation)

          # One id shared by every row this call creates (every group in a shared
          # lecture, or the lone row for an unshared one) — Destroy and the new
          # /schedule_events/:id/batch endpoint use it to find siblings.
          batch_id = SecureRandom.uuid

          recommendation.load_requirement_ids.map do |lr_id|
            ev = se_repo.create(
              load_requirement_id: lr_id,
              time_slot_id:        recommendation.time_slot_id,
              room_id:             recommendation.room_id,
              week_type_id:        recommendation.week_type_id,
              day_of_week:         recommendation.day_of_week,
              specific_date:       recommendation.specific_date,
              subgroup_number:     recommendation.subgroup_number,
              status:              "scheduled",
              is_manual_change:    false,
              event_batch_id:      batch_id
            )

            recommendation.teacher_on_kafedra_ids.each do |tok_id|
              et_repo.create(event_id: ev.id, teacher_on_kafedra_id: tok_id)
            end

            event_room_repo.replace_for_event(event_id: ev.id, room_ids: recommendation.event_room_ids)

            semester_id = notify.semester_id_for(lr_id)
            if semester_id
              notify.enqueue_for(
                load_requirement_id: lr_id,
                semester_id:         semester_id,
                change:              :created
              )
            end

            se_repo.fetch(ev.id) # re-fetch with full aggregate graph, mirrors Actions::ScheduleEvents::Create
          end
        end

        created
      rescue SlotTakenError => e
        throw_failure(Failure([:slot_taken, e.message]))
      rescue HoursExceededError
        throw_failure(Failure([:hours_exceeded, "The selected week type exceeds the workload hours"]))
      rescue RoomCapacityError
        throw_failure(Failure([:room_capacity, "The selected room does not have enough reported capacity"]))
      rescue StandardError => e
        Hanami.app["logger"].error("CreateScheduleEventForStream failed",
                                    exception_class: e.class.name)
        throw_failure(Failure([:schedule_event_create_failed, "request could not be processed"]))
      end

      private

      SlotTakenError = Class.new(StandardError)
      HoursExceededError = Class.new(StandardError)
      RoomCapacityError = Class.new(StandardError)

      def valid_assignments?(recommendation)
        ids = recommendation.load_requirement_ids.map(&:to_i).uniq
        teacher_ids = recommendation.teacher_on_kafedra_ids.map(&:to_i).uniq
        room_ids = [recommendation.room_id, *recommendation.event_room_ids].compact.map(&:to_i)
        return false if ids.empty? || teacher_ids.size > APIGeteway::EventLimits::MAX_TEACHERS || room_ids.size > APIGeteway::EventLimits::MAX_ROOMS || room_ids.uniq.size != room_ids.size
        return false if room_ids.any? { |id| rooms.about(id).nil? }
        assigned = assignments.for_requirements(requirement_ids: ids)
        ids.all? do |id|
          allowed = Array(assigned[id]).map { |row| row.teacher_on_kafedra_id.to_i }
          (teacher_ids - allowed).empty?
        end
      end

      def insufficient_room_capacity?(recommendation)
        requirements_for_capacity = recommendation.load_requirement_ids.map do |id|
          requirements.by_pk_with_stream(id).first
        end
        raise ArgumentError, "Cannot resolve workload requirement" if requirements_for_capacity.any?(&:nil?)

        required_capacity = requirements_for_capacity.sum do |requirement|
          (requirement.curriculum_stream&.student_group_semester&.students_now || 0).to_i
        end
        capacities = rooms.capacities_for([recommendation.room_id, *recommendation.event_room_ids]).values
        capacities.any? && capacities.none?(&:nil?) && capacities.sum(&:to_i) < required_capacity
      end

      def exceeds_hours?(recommendation)
        week_code = week_types.by_pk(recommendation.week_type_id).first&.fetch(:code, nil).to_s
        recommendation.load_requirement_ids.any? do |id|
          requirement = requirements.by_pk_with_stream(id).first
          raise ArgumentError, "Cannot resolve workload requirement" unless requirement

          subgroup = recommendation.subgroup_number.to_i
          breakdown = se_repo.event_breakdown_for(
            requirement_ids: [id], subgroup_number: subgroup.positive? ? subgroup : nil
          )[id] || {}
          hours_calculator.control_sum_after_event(
            hours_per_event: requirement.hours_per_event,
            hours_assigned: requirement.hours_assigned,
            breakdown:, week_type_code: week_code
          ).negative?
        end
      end

      def resources_taken?(recommendation)
        periods = recommendation.load_requirement_ids.uniq.map do |id|
          requirement = requirements.by_pk_with_stream(id).first
          requirement&.curriculum_stream&.student_group_semester
        end
        raise ArgumentError, "Cannot resolve placement semester" if periods.empty? || periods.any?(&:nil?)
        semester_ids = periods.map(&:semester_id).uniq
        raise ArgumentError, "Placement spans multiple semesters" unless semester_ids.one?
        week_code = week_types.by_pk(recommendation.week_type_id).first&.fetch(:code, nil).to_s

        slot = {
          week_type_id:  recommendation.week_type_id,
          day_of_week:   recommendation.day_of_week,
          time_slot_id:  recommendation.time_slot_id,
          semester_id:   semester_ids.first,
          specific_date: recommendation.specific_date
        }
        return true if rooms.reservation_conflict?(
          room_ids: [recommendation.room_id, *recommendation.event_room_ids].compact, group_semester_ids: periods.map(&:id),
          week_type_code: week_code, day_of_week: recommendation.day_of_week,
          time_slot_id: recommendation.time_slot_id, specific_date: recommendation.specific_date
        )
        return true if [recommendation.room_id, *recommendation.event_room_ids].compact.any? { |id| rooms.has_occupied?(room_id: id, **slot) }
        return true if recommendation.teacher_on_kafedra_ids.any? do |id|
          teachers.has_occupied?(teacher_on_kafedra_id: id, **slot)
        end

        periods.map(&:group_id).uniq.any? do |id|
          groups.has_occupied?(group_id: id, target_subgroup: recommendation.subgroup_number, **slot)
        end
      end
    end
  end
end
