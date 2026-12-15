# frozen_string_literal: true

module Admin
  module Scheduling
    # Coordinator Operation for schedule recommendations.
    #
    # Given a load_requirement_id, determines whether the requirement needs
    # whole-group or split-subgroup scheduling (via SubgroupPolicy), then runs
    # the PlacementStrategy once per subgroup and returns a flat ranked list
    # of Recommendation value objects.
    #
    # For split labs (subgroups [1, 2]) each Recommendation carries its
    # subgroup_number so the client can group/filter as needed.
    #
    # Returns Success(Array<Values::Recommendation>) or Failure([code, message]).
    class RecommendPlacements < Admin::Operation
      include Deps[
        slr_repo:                "repos.study_load_requirement_repo",
        se_repo:                 "repos.schedule_event_repo",
        ta_repo:                 "repos.teaching_assignment_repo",
        arr_repo:                "repos.assignment_room_reference_repo",
        ttc_repo:                "repos.teacher_time_constraint_repo",
        hours_calculator:        "scheduling.hours_calculator",
        week_type_policy:        "scheduling.week_type_policy",
        subgroup_policy:         "scheduling.subgroup_policy",
        teachers:                "relations.teachers",
        rooms:                   "relations.rooms",
        student_groups:          "relations.student_groups",
        student_group_semesters: "relations.student_group_semesters",
        time_slots:              "relations.time_slots",
        week_types:              "relations.week_types",
        settings:                "settings"
      ]
      include Dry::Monads[:result]

      # @param load_requirement_id [Integer]
      # @param split_threshold     [Integer, nil] override lab-split threshold for this request
      # @param target_day          [Integer, nil] when set, only recommend for this day_of_week (1-6)
      # @param target_slot_id      [Integer, nil] when set, only recommend for this time_slot_id
      # @return Success(Array<Values::Recommendation>) | Failure([code, message])
      def call(load_requirement_id:, split_threshold: nil, target_day: nil, target_slot_id: nil, period_kind: nil)
        requirement = load_requirement!(load_requirement_id)

        # Determine whether to schedule whole-group or two sub-groups.
        gss       = requirement.curriculum_stream.student_group_semester
        threshold = split_threshold || settings.lab_split_threshold
        subgroups = subgroup_policy.call(
          activity_short_name: requirement.activity_type&.short_name,
          students_now:        gss&.students_now,
          lab_code:            settings.lab_activity_code,
          threshold:           threshold,
          split_strategy:      requirement.respond_to?(:split_strategy) ? requirement.split_strategy : nil
        )

        all_recs = subgroups.flat_map do |sg_num|
          ctx = build_context(requirement, sg_num)
          next [] unless ctx.remaining_hours.positive?

          candidate_week_types = week_type_policy.call(remaining_hours: ctx.remaining_hours,
                                                       requirement:     ctx.requirement)
          build_strategy(candidate_week_types, ctx,
                         target_day:     target_day,
                         target_slot_id: target_slot_id,
                         forced_week_type_code: period_kind.to_s == "semester" ? nil : period_kind).recommend(ctx)
        end

        throw_failure(Failure([:no_remaining_hours,
                              "No remaining hours for requirement #{load_requirement_id}"])) if all_recs.empty?

        all_recs
      rescue ArgumentError
        throw_failure(Failure([:not_found, "The requested schedule data is invalid"]))
      rescue StandardError => e
        Hanami.app["logger"].error(
          "RecommendPlacements: StandardError caught",
          exception_class: e.class.name
        )
        throw_failure(Failure([:recommendation_failed, "request could not be processed"]))
      end

      private

      # Loads the requirement with stream + group_semester data needed for SubgroupPolicy.
      # Raises ArgumentError if not found (converted to Failure by rescue in call).
      def load_requirement!(load_requirement_id)
        req = slr_repo.by_pk_with_stream(load_requirement_id).first
        raise ArgumentError, "StudyLoadRequirement #{load_requirement_id} not found" unless req
        req
      end

      # Builds a fully-enriched RequirementContext for the given subgroup.
      # All DB lookups are batched; hours/existing_events are scoped to the subgroup.
      #
      # @param requirement    [ROM object]  already loaded with stream + student_group_semester
      # @param subgroup_number [Integer]   0=whole group, 1 or 2 for split sub-groups
      def build_context(requirement, subgroup_number)
        lr_id       = requirement.id
        stream      = requirement.curriculum_stream
        gss         = stream.student_group_semester
        semester_id = gss.semester_id

        # nil filter = count all events; >0 = count only that subgroup's events
        sg_filter = subgroup_number > 0 ? subgroup_number : nil

        # Sibling group_semester_ids (other groups in the same поток)
        siblings_map    = slr_repo.stream_siblings_for(requirements: [requirement], semester_id: semester_id)
        sibling_gsi_ids = siblings_map[lr_id] || []

        # Requirements for sibling group_semesters (for fan-out on accept)
        sibling_reqs = slr_repo.sibling_requirements_for(
          requirement:                requirement,
          sibling_group_semester_ids: sibling_gsi_ids
        )

        # All group_semester_ids (primary + siblings) and their student_group.id values
        primary_gsi = gss.id
        all_gsi_ids = ([primary_gsi] + sibling_gsi_ids).uniq
        sgs_rows    = student_group_semesters.where(id: all_gsi_ids).to_a
        group_ids   = sgs_rows.map { |r| r.respond_to?(:group_id) ? r.group_id : r[:group_id] }.uniq
        required_capacity = sgs_rows.sum { |r| (r.respond_to?(:students_now) ? r.students_now : r[:students_now]).to_i }

        # Assigned teachers for this requirement
        teachers_by_req  = ta_repo.for_requirements(requirement_ids: [lr_id])
        assignments      = teachers_by_req[lr_id] || []
        tok_ids          = assignments.map(&:teacher_on_kafedra_id)
        teacher_ids_list = assignments.map { |ta| ta.teacher_on_kafedra&.teacher_id }.compact.uniq

        # Candidate rooms (priority_level ASC = highest priority first)
        rooms_by_req       = arr_repo.for_requirements(requirement_ids: [lr_id])
        room_refs          = rooms_by_req[lr_id] || []
        candidate_room_ids = room_refs.sort_by(&:priority_level).map(&:room_id)
        room_capacities = room_refs.to_h { |reference| [reference.room_id, reference.room&.capacity] }
        reserved_room_slots = rooms.reserved_slots_for(
          room_ids: candidate_room_ids, group_semester_ids: all_gsi_ids
        )

        # Teacher time constraints for the assigned teachers
        ttc_rows = ttc_repo.for_semester(semester_id).select { |r|
          teacher_id = r.respond_to?(:teacher_id) ? r.teacher_id : r[:teacher_id]
          teacher_ids_list.include?(teacher_id)
        }

        # Hours remaining (scoped to this subgroup for split labs)
        breakdown    = se_repo.event_breakdown_for(requirement_ids: [lr_id], subgroup_number: sg_filter)
        existing     = se_repo.existing_events_for(load_requirement_id: lr_id, subgroup_number: sg_filter)
        hours_result = hours_calculator.call(
          hours_per_event: requirement.hours_per_event,
          hours_assigned:  requirement.hours_assigned,
          breakdown:       breakdown
        )

        Values::RequirementContext.new(
          requirement:                             requirement,
          semester_id:                             semester_id,
          stream:                                  stream,
          sibling_group_ids:                       group_ids,
          teacher_on_kafedra_ids:                  tok_ids,
          teacher_ids:                             teacher_ids_list,
          candidate_room_ids:                      candidate_room_ids,
          room_capacities:                         room_capacities,
          reserved_room_slots:                     reserved_room_slots,
          required_capacity:                       required_capacity,
          remaining_hours:                         hours_result[:control_sum],
          existing_events:                         existing,
          ttc_rows:                                ttc_rows,
          sibling_group_semester_ids_for_context:  all_gsi_ids,
          load_requirement_ids_for_context:        ([lr_id] + sibling_reqs.map(&:id)).uniq,
          subgroup_number:                         subgroup_number
        )
      end

      def build_strategy(candidate_week_types, ctx, target_day: nil, target_slot_id: nil, forced_week_type_code: nil)
        all_week_types   = week_types.to_a
        week_type_code_by_id = all_week_types.to_h do |week_type|
          code = week_type.respond_to?(:code) ? week_type.code : week_type[:code]
          id = week_type.respond_to?(:id) ? week_type.id : week_type[:id]
          [id, code.to_s]
        end
        week_type_id_map = {}
        all_week_types.each do |wt|
          code = wt.respond_to?(:code) ? wt.code : wt[:code]
          id   = wt.respond_to?(:id)   ? wt.id   : wt[:id]
          case code
          when "both" then week_type_id_map["both"] = id if candidate_week_types.include?(:both)
          when "even" then week_type_id_map["even"] = id if candidate_week_types.include?(:alternating)
          when "odd"  then week_type_id_map["odd"]  = id if candidate_week_types.include?(:alternating)
          when "lecture_week", "credit_week", "exam_session"
            week_type_id_map[code] = id if code == forced_week_type_code
          end
        end

        all_slots = time_slots.order(:call_number).to_a
        grid      = Grid.new(
          time_slots:      all_slots,
          week_type_ids:   week_type_id_map,
          target_day:      target_day,
          target_slot_id:  target_slot_id
        )

        teacher_avail = Constraints::TeacherAvailabilityConstraint.new(teachers_relation: teachers)
        group_avail   = Constraints::GroupAvailabilityConstraint.new(student_groups_relation: student_groups)
        room_avail    = Constraints::RoomAvailabilityConstraint.new(
          rooms_relation: rooms, week_type_code_by_id:
        )
        both_week_type_id = all_week_types.find do |week_type|
          (week_type.respond_to?(:code) ? week_type.code : week_type[:code]) == "both"
        end&.then { |week_type| week_type.respond_to?(:id) ? week_type.id : week_type[:id] }
        teacher_tw    = Constraints::TeacherTimeWindowConstraint.new(
          ttc_rows: ctx.ttc_rows, both_week_type_id:
        )
        pairing       = Constraints::PairingConstraint.new(max_call_number: Grid::MAX_CALL_NUMBER)
        scorer        = PlacementScorer.new

        Strategies::PlacementStrategy.new(
          grid:            grid,
          constraints:     [teacher_avail, group_avail, teacher_tw, pairing],
          room_constraint: room_avail,
          scorer:          scorer
        )
      end
    end
  end
end
