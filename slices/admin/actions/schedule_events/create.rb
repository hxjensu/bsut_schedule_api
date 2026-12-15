# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleEvents
      class Create < Admin::Action
        include Deps[
          repo:                "repos.schedule_event_repo",
          event_room_repo:     "repos.event_room_repo",
          et_repo:             "repos.event_teacher_repo",
          ta_repo:             "repos.teaching_assignment_repo",
          requirements:        "repos.study_load_requirement_repo",
          period_repo:         "repos.student_group_semester_period_repo",
          period_rules:         "repos.activity_type_period_rule_repo",
          hours_calculator:     "scheduling.hours_calculator",
          week_types:          "relations.week_types",
          rooms:               "relations.rooms",
          teachers:            "relations.teachers",
          groups:              "relations.student_groups",
          notify:              "scheduling.notify_schedule_changed",
          validation_contract: "contracts.schedule_events.create_contract",
          presenter:           "presenters.schedule_event_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          # Extract teacher IDs before passing attrs to the repo (not a DB column).
          event_attrs = request.params[:schedule_event].to_h
          tok_ids     = Array(event_attrs.delete(:teacher_on_kafedra_ids))
          additional_room_ids = Array(event_attrs.delete(:event_room_ids)).map(&:to_i).uniq.reject(&:zero?)
          lr_id       = event_attrs[:load_requirement_id].to_i

          if event_attrs[:specific_date]
            date = Date.parse(event_attrs[:specific_date].to_s)
            event_attrs[:specific_date] = date
            event_attrs[:day_of_week] = APIGeteway::WeekParity.day_of_week(date)
          end

          assigned_ids = Array(ta_repo.for_requirements(requirement_ids: [lr_id])[lr_id])
            .filter_map { |assignment| assignment.respond_to?(:teacher_on_kafedra_id) ? assignment.teacher_on_kafedra_id.to_i : assignment[:teacher_on_kafedra_id].to_i }
          tok_ids = tok_ids.map(&:to_i).uniq
          unless tok_ids.empty? || (tok_ids.length <= APIGeteway::EventLimits::MAX_TEACHERS && (tok_ids - assigned_ids).empty?)
            response.status = 422
            response.body = { errors: { teacher_on_kafedra_ids: ["teachers must be assigned to the workload and respect the event limit"] } }.to_json
            return
          end

          requirement = requirements.by_pk_with_stream(lr_id).first
          group_semester = requirement&.curriculum_stream&.student_group_semester
          unless group_semester
            response.status = 422
            response.body = { errors: { load_requirement_id: ["workload was not found"] } }.to_json
            return
          end

          subgroup = event_attrs[:subgroup_number].to_i
          split_strategy = requirement.split_strategy.to_s.upcase if requirement.respond_to?(:split_strategy)
          if (split_strategy == "TOGETHER" && subgroup != 0) || (split_strategy == "SEPARATE" && ![0, 1, 2].include?(subgroup))
            response.status = 422
            response.body = { errors: { subgroup_number: ["subgroup does not match the workload split strategy"] } }.to_json
            return
          end

          unless date_allowed_for_week_type?(group_semester.id, event_attrs[:week_type_id], event_attrs[:specific_date])
            response.status = 422
            response.body = { errors: { specific_date: ["date is outside the configured scheduling period"] } }.to_json
            return
          end

          period_code = week_types.by_pk(event_attrs[:week_type_id].to_i).first&.fetch(:code, nil).to_s
          if APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(period_code) &&
             !period_rules.allowed?(activity_type_id: requirement.activity_type_id, period_kind: period_code)
            response.status = 422
            response.body = { errors: { week_type_id: ["the activity type is not allowed in the selected period"] } }.to_json
            return
          end

          duplicate = requirements.by_pk_with_stream(lr_id).first &&
            repo.existing_events_for(load_requirement_id: lr_id, subgroup_number: event_attrs[:subgroup_number].to_i)
              .any? do |existing|
                existing[:day_of_week].to_i == event_attrs[:day_of_week].to_i &&
                  existing[:time_slot_id].to_i == event_attrs[:time_slot_id].to_i &&
                  existing[:week_type_id].to_i == event_attrs[:week_type_id].to_i &&
                  existing[:specific_date].to_s == event_attrs[:specific_date].to_s
              end
          if duplicate
            response.status = 409
            response.body = { errors: { duplicate: ["this workload already has the selected timetable cell"] } }.to_json
            return
          end

          if event_attrs[:room_id].to_i.positive? && rooms.about(event_attrs[:room_id].to_i).nil?
            response.status = 422
            response.body = { errors: { room_id: ["room was not found"] } }.to_json
            return
          end

          primary_room_id = event_attrs[:room_id].to_i
          if additional_room_ids.include?(primary_room_id)
            response.status = 422
            response.body = { errors: { event_room_ids: ["additional rooms must differ from the primary room"] } }.to_json
            return
          end
          if additional_room_ids.length > APIGeteway::EventLimits::MAX_ROOMS - 1 || additional_room_ids.any? { |room_id| rooms.about(room_id).nil? }
            response.status = 422
            response.body = { errors: { event_room_ids: ["one or more additional rooms are invalid or exceed the event limit"] } }.to_json
            return
          end
          all_room_ids = ([primary_room_id] + additional_room_ids).reject(&:zero?)
          required_capacity = group_semester.students_now.to_i
          if event_attrs[:status].to_s != "cancelled" && insufficient_room_capacity?(all_room_ids, required_capacity)
            response.status = 422
            response.body = { errors: { room_capacity: ["selected rooms do not have enough reported capacity"] } }.to_json
            return
          end

          rec = repo.with_placement_lock do
            if event_attrs[:status].to_s != "cancelled"
              slot = { week_type_id: event_attrs[:week_type_id].to_i, day_of_week: event_attrs[:day_of_week].to_i,
                       time_slot_id: event_attrs[:time_slot_id].to_i, semester_id: group_semester.semester_id,
                       specific_date: event_attrs[:specific_date] }
              conflict = event_attrs[:room_id].to_i.positive? && rooms.has_occupied?(room_id: event_attrs[:room_id].to_i, **slot)
              conflict ||= additional_room_ids.any? { |room_id| rooms.has_occupied?(room_id:, **slot) }
              conflict ||= rooms.reservation_conflict?(
                room_ids: [event_attrs[:room_id].to_i, *additional_room_ids],
                group_semester_ids: [group_semester.id], week_type_code: period_code,
                day_of_week: event_attrs[:day_of_week], time_slot_id: event_attrs[:time_slot_id],
                specific_date: event_attrs[:specific_date]
              )
              conflict ||= groups.has_occupied?(group_id: group_semester.group_id, target_subgroup: event_attrs[:subgroup_number].to_i, **slot)
              conflict ||= tok_ids.any? { |id| teachers.has_occupied?(teacher_on_kafedra_id: id, **slot) }
              next nil if conflict
            end

            budget_subgroups = split_strategy == "SEPARATE" && subgroup.zero? ? [1, 2] : [subgroup.positive? ? subgroup : nil]
            hours_exceeded = budget_subgroups.any? do |number|
              breakdown = repo.event_breakdown_for(requirement_ids: [lr_id], subgroup_number: number)[lr_id] || {}
              hours_calculator.control_sum_after_event(
                hours_per_event: requirement.hours_per_event,
                hours_assigned: requirement.hours_assigned,
                breakdown:, week_type_code: period_code
              ).negative?
            end
            next :hours_exceeded if hours_exceeded

            event = repo.create(repo.writable(event_attrs))
            tok_ids.each { |tok_id| et_repo.create(event_id: event.id, teacher_on_kafedra_id: tok_id) }
            additional_room_ids.each { |room_id| event_room_repo.create(event_id: event.id, room_id:) }
            semester_id = notify.semester_id_for(lr_id)
            notify.enqueue_for(load_requirement_id: lr_id, semester_id: semester_id, change: :created) if semester_id
            repo.fetch(event.id)   # re-fetch with full aggregate graph
          end

          if rec == :hours_exceeded
            response.status = 422
            response.body = { errors: { hours: ["the selected week type exceeds the workload hours"] } }.to_json
            return
          end

          unless rec
            response.status = 409
            response.body = { errors: { slot_taken: ["the selected timetable slot is no longer available"] } }.to_json
            return
          end

          present(request, response, presenter, rec, status: 201)
        end

        private

        def insufficient_room_capacity?(room_ids, required_capacity)
          capacities = rooms.capacities_for(room_ids).values
          capacities.any? && capacities.none?(&:nil?) && capacities.sum(&:to_i) < required_capacity
        end

        def date_allowed_for_week_type?(group_semester_id, week_type_id, date)
          code = week_types.by_pk(week_type_id.to_i).first&.fetch(:code, nil).to_s
          return true unless APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(code)
          return false unless date

          period = period_repo.for_group_semester(group_semester_id).find { |row| row[:period_kind].to_s == code }
          period && period[:start_date] && period[:end_date] && date.between?(Date.parse(period[:start_date].to_s), Date.parse(period[:end_date].to_s))
        end
      end
    end
  end
end
