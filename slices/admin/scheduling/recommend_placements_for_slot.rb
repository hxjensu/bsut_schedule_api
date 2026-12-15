# frozen_string_literal: true

module Admin
  module Scheduling
    # Application service for the "click-a-slot" recommendation flow.
    #
    # The scheduler works from the timetable grid: they see a group, pick an empty slot
    # (day + time), and want to know what can be scheduled there. This operation is the
    # Anti-Corruption Layer between that UI vocabulary and the domain engine.
    #
    # Input:  student_group_semester_id, day_of_week, time_slot_id
    # Output: Success(Array<Values::SlotRecommendationGroup>) — one group per
    #         (pending requirement × subgroup) combination, enriched with display metadata.
    #
    # Each group contains:
    #   - Human-readable requirement info (subject name, activity type, teacher names, room name)
    #   - Per-subgroup hours data (actual_hours, control_sum)
    #   - Ranked placement candidates, each with the full accept payload for
    #     POST /admin/schedule_events/from_recommendation
    #
    # DB query budget: 5 batched queries + N targeted recommendation scans
    # (N = pending requirement count; each scans ≤3 grid cells via the targeted Grid).
    class RecommendPlacementsForSlot < Admin::Operation
      include Deps[
        slr_repo:         "repos.study_load_requirement_repo",
        se_repo:          "repos.schedule_event_repo",
        ta_repo:          "repos.teaching_assignment_repo",
        arr_repo:         "repos.assignment_room_reference_repo",
        hours_calculator: "scheduling.hours_calculator",
        subgroup_policy:  "scheduling.subgroup_policy",
        recommend:        "scheduling.recommend_placements",
        settings:         "settings"
      ]
      include Dry::Monads[:result]

      # @param student_group_semester_id [Integer]
      # @param day_of_week               [Integer]  1=Mon … 6=Sat
      # @param time_slot_id              [Integer]  FK to time_slots
      # @param split_threshold           [Integer, nil] per-request override for lab split
      # @return Success(Array<Values::SlotRecommendationGroup>) | Failure([code, message])
      def call(student_group_semester_id:, day_of_week:, time_slot_id:, split_threshold: nil, period_kind: nil)
        # 1. Load all requirements for the group (includes activity_type + curriculum_stream → subject).
        requirements = slr_repo.by_group_semester(group_semester_id: student_group_semester_id)
        throw_failure(Failure([:not_found,
                              "No requirements found for group_semester #{student_group_semester_id}"])) if requirements.empty?

        req_ids   = requirements.map(&:id)
        threshold = split_threshold || settings.lab_split_threshold

        # 2. Determine subgroup split policy for each requirement (pure in-memory, no DB).
        subgroups_for = requirements.to_h do |req|
          gss = req.curriculum_stream.student_group_semester
          sgs = subgroup_policy.call(
            activity_short_name: req.activity_type&.short_name,
            students_now:        gss&.students_now,
            lab_code:            settings.lab_activity_code,
            threshold:           threshold,
            split_strategy:      req.respond_to?(:split_strategy) ? req.split_strategy : nil
          )
          [req.id, sgs]
        end

        # 3. Batch whole-group breakdowns for the pending-hours filter (1 query).
        whole_breakdowns = se_repo.event_breakdown_for(requirement_ids: req_ids)

        split_ids = requirements.select { |r| subgroups_for[r.id] != [0] }.map(&:id)
        sg1_breakdowns = split_ids.empty? ? {} : se_repo.event_breakdown_for(requirement_ids: split_ids, subgroup_number: 1)
        sg2_breakdowns = split_ids.empty? ? {} : se_repo.event_breakdown_for(requirement_ids: split_ids, subgroup_number: 2)

        # Keep a split requirement pending until both subgroup budgets are exhausted.
        pending = requirements.select do |req|
          subgroups_for[req.id].any? do |number|
            breakdown = subgroup_breakdown(number, req.id, whole_breakdowns, sg1_breakdowns, sg2_breakdowns)
            hours_calculator.call(hours_per_event: req.hours_per_event,
              hours_assigned: req.hours_assigned, breakdown: breakdown)[:control_sum].positive?
          end
        end

        throw_failure(Failure([:no_remaining_hours,
                              "All requirements for group_semester #{student_group_semester_id} are fully scheduled"])) if pending.empty?

        pending_ids = pending.map(&:id)

        # 5. Batch-load teachers and rooms for all pending requirements (2 queries).
        teachers_by_req = ta_repo.for_requirements(requirement_ids: pending_ids)
        rooms_by_req    = arr_repo.for_requirements(requirement_ids: pending_ids)
        room_info       = build_room_info(rooms_by_req)

        # 7. Get targeted placement candidates per pending requirement and build groups.
        groups = pending.flat_map do |req|
          recs = recommend.call(
            load_requirement_id: req.id,
            split_threshold:     split_threshold,
            target_day:          day_of_week,
            target_slot_id:      time_slot_id,
            period_kind:
          ).value_or([])

          if recs.empty?
            $stderr.puts "[RecommendPlacementsForSlot] recommend.call returned empty for req=#{req.id} day=#{day_of_week} slot=#{time_slot_id}"
          end

          next [] if recs.empty?

          requires_split = subgroups_for[req.id] != [0]

          recs.group_by(&:subgroup_number).map do |sg_num, sg_recs|
            breakdown = subgroup_breakdown(sg_num, req.id, whole_breakdowns, sg1_breakdowns, sg2_breakdowns)
            hours     = hours_calculator.call(
              hours_per_event: req.hours_per_event,
              hours_assigned:  req.hours_assigned,
              breakdown:       breakdown
            )

            Values::SlotRecommendationGroup.new(
              requirement:     req,
              actual_hours:    hours[:actual_hours],
              control_sum:     hours[:control_sum],
              requires_split:  requires_split,
              subgroup_number: sg_num,
              teachers:        teachers_by_req[req.id] || [],
              room_info:       room_info,
              placements:      sg_recs.sort_by { |r| -r.score }
            )
          end
        end

        throw_failure(Failure([:slot_unavailable,
                              "No viable placements at day=#{day_of_week}, slot=#{time_slot_id} " \
                              "for group_semester #{student_group_semester_id}"])) if groups.empty?

        groups
      rescue StandardError => e
        Hanami.app["logger"].error("RecommendPlacementsForSlot failed",
                                    exception_class: e.class.name)
        throw_failure(Failure([:recommendation_failed, "request could not be processed"]))
      end

      private

      # Builds a flat room_id → {name:, number:} lookup from batched room refs.
      def build_room_info(rooms_by_req)
        rooms_by_req.values.flatten.each_with_object({}) do |ref, h|
          room = ref.room
          h[room.id] = { name: room.name, number: room.number } if room
        end
      end

      # Selects the correct pre-fetched breakdown hash for a (req_id, subgroup_number) pair.
      def subgroup_breakdown(sg_num, req_id, whole, sg1, sg2)
        case sg_num
        when 1 then sg1[req_id] || {}
        when 2 then sg2[req_id] || {}
        else        whole[req_id] || {}
        end
      end
    end
  end
end
