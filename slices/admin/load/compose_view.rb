# frozen_string_literal: true

module Admin
  module Load
    # Read-only composition service — not an Operation, no transaction.
    # Enriches a scoped list of study_load_requirement ROM objects with:
    #   - stream_siblings       (other group_semesters sharing the same поток, as bare ids)
    #   - stream_sibling_groups (the same group_semesters, hydrated for display)
    #   - teachers              (teaching_assignments with teacher/kafedra)
    #   - reservations          (assignment_room_references with room)
    #
    # All lookups are batched (no N+1).
    class ComposeView
      include Deps[
        slr_repo:          "repos.study_load_requirement_repo",
        sgs_repo:          "repos.student_group_semester_repo",
        ta_repo:           "repos.teaching_assignment_repo",
        arr_repo:          "repos.assignment_room_reference_repo",
        event_repo:        "repos.schedule_event_repo",
        hours_calculator:  "scheduling.hours_calculator"
      ]

      # Struct representing one enriched load line returned to callers.
      LoadEntry = Struct.new(:requirement, :teachers, :stream_siblings, :stream_sibling_groups,
                             :reservations, :breakdown, :actual_hours, :control_sum, :subgroup_hours,
                             keyword_init: true)

      # @param requirements [Array] ROM requirement objects (from slr_repo scoping methods)
      # @param semester_id  [Integer, nil] semester for sibling lookup;
      #                     nil → siblings array will be empty
      # @return [Array<LoadEntry>]
      def call(requirements:, semester_id:)
        return [] if requirements.empty?

        req_ids = requirements.map { |r| r.id.to_i }

        siblings_by_req  = slr_repo.stream_siblings_for(requirements: requirements,
                                                         semester_id: semester_id || 0)
        teachers_by_req  = ta_repo.for_requirements(requirement_ids: req_ids)
        rooms_by_req     = arr_repo.for_requirements(requirement_ids: req_ids)
        breakdowns_by_req = event_repo.event_breakdown_for(requirement_ids: req_ids)

        split_ids = requirements.select { |req| req.split_strategy.to_s.upcase == "SEPARATE" }.map(&:id)
        subgroup_breakdowns = [1, 2].to_h do |number|
          [number, event_repo.event_breakdown_for(requirement_ids: split_ids, subgroup_number: number)]
        end

        # Sibling ids routinely fall outside req_ids' own requirements/entries, so their
        # display data (group/course) is never otherwise loaded by this call — hydrate
        # them here rather than relying on other rows in the same response to carry it.
        sibling_gsids   = siblings_by_req.values.flatten.uniq
        groups_by_gsid  = sgs_repo.find_with_group_by_ids(sibling_gsids).each_with_object({}) { |gs, h| h[gs.id] = gs }

        requirements.map do |req|
          breakdown = breakdowns_by_req[req.id] || {}
          hours     = hours_calculator.call(
            hours_per_event: req.hours_per_event,
            hours_assigned:  req.hours_assigned,
            breakdown:       breakdown
          )
          sibling_ids = siblings_by_req[req.id] || []
          LoadEntry.new(
            requirement:           req,
            teachers:              teachers_by_req[req.id]  || [],
            stream_siblings:       sibling_ids,
            stream_sibling_groups: sibling_ids.filter_map { |gsid| groups_by_gsid[gsid] },
            reservations:          rooms_by_req[req.id]     || [],
            breakdown:             breakdown,
            actual_hours:          hours[:actual_hours],
            control_sum:           hours[:control_sum],
            subgroup_hours: split_ids.include?(req.id) ? [1, 2].to_h do |number|
              [number, hours_calculator.call(hours_per_event: req.hours_per_event,
                hours_assigned: req.hours_assigned, breakdown: subgroup_breakdowns[number][req.id] || {})]
            end : {}
          )
        end
      end
    end
  end
end
