# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleEvents
      class Update < Admin::Action
        include Deps[
          repo:                "repos.schedule_event_repo",
          event_room_repo:     "repos.event_room_repo",
          et_repo:             "repos.event_teacher_repo",
          notify:              "scheduling.notify_schedule_changed",
          slr_repo:            "repos.study_load_requirement_repo",
          ta_repo:             "repos.teaching_assignment_repo",
          period_repo:         "repos.student_group_semester_period_repo",
          period_rules:         "repos.activity_type_period_rule_repo",
          hours_calculator:     "scheduling.hours_calculator",
          week_types:          "relations.week_types",
          rooms:               "relations.rooms",
          teachers:            "relations.teachers",
          student_groups:      "relations.student_groups",
          validation_contract: "contracts.schedule_events.update_contract",
          presenter:           "presenters.schedule_event_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          id = request.params[:id].to_i
          attrs = repo.writable(request.params[:schedule_event].to_h)
          raw_attrs = request.params[:schedule_event].to_h
          teacher_ids = raw_attrs.key?(:teacher_on_kafedra_ids) ? Array(raw_attrs[:teacher_on_kafedra_ids]).map(&:to_i).uniq.reject(&:zero?) : nil
          additional_room_ids = raw_attrs.key?(:event_room_ids) ? Array(raw_attrs[:event_room_ids]).map(&:to_i).uniq.reject(&:zero?) : nil
          attrs.delete(:teacher_on_kafedra_ids)
          attrs.delete(:event_room_ids)
          repo.with_placement_lock do
            existing = repo.load_one_for_update(id)

            unless existing
              response.status = 404
              response.body = { error: "Schedule event not found" }.to_json
              return
            end

            # Reassigning an event to another load requirement changes its ownership
            # boundary. The route authorizes the existing event, so keep this endpoint
            # limited to placement/status edits and require the create flow for a new
            # requirement.
            if attrs.key?(:load_requirement_id) && attrs[:load_requirement_id].to_i != event_value(existing, :load_requirement_id).to_i
              response.status = 422
              response.body = { errors: { load_requirement_id: ["cannot be changed"] } }.to_json
              return
            end

            if attrs.key?(:room_id) && attrs[:room_id].to_i.positive? && rooms.about(attrs[:room_id].to_i).nil?
              response.status = 422
              response.body = { errors: { room_id: ["room was not found"] } }.to_json
              return
            end

            lr_id = event_value(existing, :load_requirement_id).to_i
            if teacher_ids
              assigned_ids = Array(ta_repo.for_requirements(requirement_ids: [lr_id])[lr_id]).map { |assignment| event_value(assignment, :teacher_on_kafedra_id).to_i }
              unless teacher_ids.length <= APIGeteway::EventLimits::MAX_TEACHERS && (teacher_ids - assigned_ids).empty?
                response.status = 422
                response.body = { errors: { teacher_on_kafedra_ids: ["teachers must be assigned to the workload"] } }.to_json
                return
              end
            end
            if additional_room_ids
              primary_room_id = (attrs[:room_id] || event_value(existing, :room_id)).to_i
              if additional_room_ids.include?(primary_room_id) || additional_room_ids.length > APIGeteway::EventLimits::MAX_ROOMS - 1 || additional_room_ids.any? { |room_id| rooms.about(room_id).nil? }
                response.status = 422
                response.body = { errors: { event_room_ids: ["additional rooms are invalid or duplicate the primary room"] } }.to_json
                return
              end
            end
            effective = event_attributes(existing).merge(attrs)
            if effective[:specific_date]
              date = Date.parse(effective[:specific_date].to_s)
              effective[:specific_date] = date
              effective[:day_of_week] = APIGeteway::WeekParity.day_of_week(date)
              attrs[:specific_date] = date
              attrs[:day_of_week] = effective[:day_of_week]
            end

            unless date_allowed_for_week_type?(effective, lr_id)
              response.status = 422
              response.body = { errors: { specific_date: ["date is outside the configured scheduling period"] } }.to_json
              return
            end

            period_code = week_types.by_pk(effective[:week_type_id].to_i).first&.fetch(:code, nil).to_s
            requirement = slr_repo.by_pk_with_stream(lr_id).first
            if APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(period_code) &&
               requirement && !period_rules.allowed?(activity_type_id: requirement.activity_type_id, period_kind: period_code)
              response.status = 422
              response.body = { errors: { week_type_id: ["the activity type is not allowed in the selected period"] } }.to_json
              return
            end

            unless subgroup_allowed_for_requirement?(effective[:subgroup_number], lr_id)
              response.status = 422
              response.body = { errors: { subgroup_number: ["subgroup does not match the workload split strategy"] } }.to_json
              return
            end

            # An unchanged submission must not revalidate legacy placement
            # conflicts or publish a schedule-change notification.
            scalar_changed = attrs.any? { |key, value| event_value(existing, key) != value }
            teachers_changed = teacher_ids && et_repo.ids_for_event(id).sort != teacher_ids.sort
            rooms_changed = additional_room_ids && event_room_repo.ids_for_event(id).sort != additional_room_ids.sort
            next unless scalar_changed || teachers_changed || rooms_changed

            effective_room_ids = if additional_room_ids
              [effective[:room_id].to_i, *additional_room_ids]
            else
              [effective[:room_id].to_i, *event_room_repo.ids_for_event(id)]
            end.reject(&:zero?)
            if effective[:status].to_s != "cancelled" && room_capacity_insufficient?(effective_room_ids, requirement_for_capacity(lr_id))
              response.status = 422
              response.body = { errors: { room_capacity: ["selected rooms do not have enough reported capacity"] } }.to_json
              return
            end

            target_subgroup = effective[:subgroup_number].to_i
            original_subgroup = event_value(existing, :subgroup_number).to_i
            original_week_code = week_types.by_pk(event_value(existing, :week_type_id).to_i).first&.fetch(:code, nil).to_s
            budget_subgroups = requirement.split_strategy.to_s.upcase == "SEPARATE" && target_subgroup.zero? ? [1, 2] : [target_subgroup.positive? ? target_subgroup : nil]
            hours_exceeded = budget_subgroups.any? do |number|
              breakdown = repo.event_breakdown_for(requirement_ids: [lr_id], subgroup_number: number)[lr_id] || {}
              replacing_week_code = (number.nil? || original_subgroup.zero? || number == original_subgroup) ? original_week_code : nil
              current_control_sum = hours_calculator.call(
                hours_per_event: requirement.hours_per_event,
                hours_assigned: requirement.hours_assigned, breakdown:
              ).fetch(:control_sum)
              projected_control_sum = hours_calculator.control_sum_after_event(
                hours_per_event: requirement.hours_per_event,
                hours_assigned: requirement.hours_assigned,
                breakdown:, week_type_code: period_code, replacing_week_type_code: replacing_week_code
              )
              projected_control_sum.negative? && projected_control_sum < current_control_sum
            end
            if hours_exceeded
              response.status = 422
              response.body = { errors: { hours: ["the selected week type exceeds the workload hours"] } }.to_json
              return
            end

            raise SlotTakenError, "the selected timetable slot is no longer available" if slot_taken?(id, effective, lr_id, teacher_ids:, additional_room_ids:)

            repo.transaction do
              repo.update(id, attrs)
              et_repo.replace_for_event(event_id: id, teacher_on_kafedra_ids: teacher_ids) if teacher_ids
              event_room_repo.replace_for_event(event_id: id, room_ids: additional_room_ids) if additional_room_ids
            end
            semester_id = notify.semester_id_for(lr_id)
            notify.enqueue_for(load_requirement_id: lr_id, semester_id: semester_id, change: :updated) if semester_id
          end

          # Reload with all associations so the presenter can render includes.
          rec = repo.fetch(id)
          unless rec
            response.status = 404
            response.body = { error: "Schedule event not found" }.to_json
            return
          end

          present(request, response, presenter, rec)
        rescue SlotTakenError => e
          response.status = 409
          response.body = { errors: { slot_taken: e.message } }.to_json
        end

        private

        SlotTakenError = Class.new(StandardError)

        def event_value(event, key)
          event.respond_to?(key) ? event.public_send(key) : event[key]
        end

        def event_attributes(event)
          event.to_h.transform_keys(&:to_sym)
        end

        def requirement_for_capacity(load_requirement_id)
          (slr_repo.by_pk_with_stream(load_requirement_id).first&.curriculum_stream&.student_group_semester&.students_now || 0).to_i
        end

        def room_capacity_insufficient?(room_ids, required_capacity)
          capacities = rooms.capacities_for(room_ids).values
          capacities.any? && capacities.none?(&:nil?) && capacities.sum(&:to_i) < required_capacity
        end

        def slot_taken?(event_id, attrs, load_requirement_id, teacher_ids: nil, additional_room_ids: nil)
          return false if attrs[:status].to_s == "cancelled"

          day = attrs[:day_of_week].to_i
          time_slot_id = attrs[:time_slot_id].to_i
          week_type_id = attrs[:week_type_id].to_i
          specific_date = attrs[:specific_date]
          return true unless (1..6).cover?(day) && time_slot_id.positive? && week_type_id.positive?

          requirement = slr_repo.by_pk_with_stream(load_requirement_id).first
          return true unless requirement

          stream = requirement.curriculum_stream
          group_semester = stream&.student_group_semester
          return true unless group_semester

          semester_id = group_semester.semester_id
          group_id = group_semester.group_id
          subgroup = attrs[:subgroup_number].to_i

          room_ids = [attrs[:room_id].to_i, *(additional_room_ids || event_room_repo.ids_for_event(event_id))].reject(&:zero?)
          week_type_code = week_types.by_pk(week_type_id).first&.fetch(:code, nil).to_s
          return true if rooms.reservation_conflict?(
            room_ids:, group_semester_ids: [group_semester.id], week_type_code:,
            day_of_week: day, time_slot_id:, specific_date:
          )
          return true if room_ids.reject(&:zero?).any? { |room_id| rooms.has_occupied?(room_id:, week_type_id:, day_of_week: day, time_slot_id:, semester_id:, specific_date:, except_event_id: event_id) }

          return true if student_groups.has_occupied?(
            group_id:, week_type_id:, day_of_week: day, time_slot_id:, target_subgroup: subgroup,
            semester_id:, specific_date:, except_event_id: event_id
          )

          ids = teacher_ids || et_repo.ids_for_event(event_id)
          ids.any? do |teacher_id|
            teachers.has_occupied?(
              teacher_on_kafedra_id: teacher_id, week_type_id:, day_of_week: day,
              time_slot_id:, semester_id:, specific_date:, except_event_id: event_id
            )
          end
        end

        def date_allowed_for_week_type?(attrs, load_requirement_id)
          date = attrs[:specific_date]
          code = week_types.by_pk(attrs[:week_type_id].to_i).first&.fetch(:code, nil).to_s
          return true unless APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(code)
          return false unless date

          requirement = slr_repo.by_pk_with_stream(load_requirement_id).first
          group_semester_id = requirement&.curriculum_stream&.student_group_semester&.id
          return false unless group_semester_id

          period = period_repo.for_group_semester(group_semester_id).find { |row| row[:period_kind].to_s == code }
          period && period[:start_date] && period[:end_date] && date.between?(Date.parse(period[:start_date].to_s), Date.parse(period[:end_date].to_s))
        end

        def subgroup_allowed_for_requirement?(subgroup_number, load_requirement_id)
          subgroup = subgroup_number.to_i
          strategy = slr_repo.by_pk_with_stream(load_requirement_id).first&.split_strategy.to_s.upcase
          return true if strategy.empty?

          (strategy == "TOGETHER" && subgroup.zero?) || (strategy == "SEPARATE" && [0, 1, 2].include?(subgroup))
        end
      end
    end
  end
end
