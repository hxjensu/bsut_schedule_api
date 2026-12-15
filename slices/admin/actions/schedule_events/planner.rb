# frozen_string_literal: true

require "rack/mock"

module Admin
  module Actions
    module ScheduleEvents
      # The planner needs atomic multi-record changes (including recurring swaps).
      # Re-enter the normal write routes so every leg uses the same authorization,
      # contracts, placement validation and outbox behavior as a single-record edit.
      class Planner < Admin::Action
        authorize_as resource: "schedule_events", action: :read
        include Deps[repo: "repos.schedule_event_repo", requirements: "repos.study_load_requirement_repo",
          assignments: "repos.teaching_assignment_repo", event_teachers: "repos.event_teacher_repo",
          event_rooms: "repos.event_room_repo", room_refs: "relations.assignment_room_references",
          rooms: "relations.rooms", weeks: "relations.week_types", notify: "scheduling.notify_schedule_changed"]

        FailedCommand = Class.new(StandardError) do
          attr_reader :status, :body, :index
          def initialize(status, body, index)
            @status, @body, @index = status, body, index
          end
        end
        ROUTES = {
          "shared" => ["POST", "/admin/schedule_events/from_recommendation", "recommendation"],
          "extend" => ["POST", "/admin/schedule_events/from_recommendation", "recommendation"],
          "stream" => ["POST", "/admin/schedule_events/from_recommendation", "recommendation"],
          "create" => ["POST", "/admin/schedule_events", "schedule_event"],
          "update" => ["PATCH", "/admin/schedule_events/%d", "schedule_event"],
          "delete" => ["DELETE", "/admin/schedule_events/%d?single=1", nil],
          "assign" => ["PUT", "/admin/study_load_requirements/%d/assignments", "assignment"],
          "load" => ["PATCH", "/admin/study_load_requirements/%d", "study_load_requirement"],
          "group" => ["PATCH", "/admin/student_groups/%d", "student_group"],
          "group_semester" => ["PATCH", "/admin/student_group_semesters/%d", "student_group_semester"]
        }.freeze

        def handle(request, response)
          commands = request.params[:commands]
          unless commands.is_a?(Array) && commands.size.between?(1, 200) && commands.all? { |command| valid_command?(command) }
            return render_json(response, { error: "invalid_planner_commands" }, status: 422)
          end
          authorization = request.env["HTTP_AUTHORIZATION"]
          account = current_account
          results = []
          repo.with_placement_lock do
            commands.each_with_index do |command, index|
              if command[:operation].to_s == "shared"
                results << create_or_extend_stream(command, request.env, authorization, account, index)
                next
              end
              if command[:operation].to_s == "extend"
                results << extend_stream(command, request.env, authorization, account, index)
                next
              end
              method, path, root = ROUTES.fetch(command[:operation].to_s)
              path = format(path, command[:id].to_i) if path.include?("%d")
              body = root ? { root => command[:attributes].to_h } : {}
              document = dispatch(path, method, body, request.env, authorization, index)
              results << document
            end
          end
          render_json(response, { data: results }, status: 200)
        rescue Admin::Authorization::Forbidden
          render_json(response, { error: "forbidden" }, status: 403)
        rescue FailedCommand => error
          render_json(response, error.body.merge(failed_index: error.index), status: error.status)
        end

        private

        def dispatch(path, method, body, parent_env, authorization, index)
          env = ::Rack::MockRequest.env_for(path, method:, input: JSON.generate(body),
            "CONTENT_TYPE" => "application/json", "HTTP_AUTHORIZATION" => authorization,
            "HTTP_ACCEPT" => "application/vnd.api+json", "REMOTE_ADDR" => parent_env["REMOTE_ADDR"])
          status, _, stream = Hanami.app.call(env)
          text = +""
          stream.each { |part| text << part }
          stream.close if stream.respond_to?(:close)
          document = text.empty? ? {} : JSON.parse(text)
          raise FailedCommand.new(status, document, index) unless status.between?(200, 299)
          document
        end

        # Find an identical scheduled lecture under the placement lock, including
        # lectures outside the groups currently shown in the browser. Only an exact
        # match can share its resources; all other collisions remain conflicts.
        def create_or_extend_stream(command, env, authorization, account, index)
          attrs = command[:attributes]
          ids = Array(attrs[:load_requirement_ids]).map(&:to_i)
          fail_invalid = -> { raise FailedCommand.new(422, { errors: { stream: ["incompatible workload or assignments"] } }, index) }
          fail_invalid.call unless ids.size.between?(1, 100) && ids.uniq.size == ids.size && ids.all?(&:positive?)
          authorizer.authorize!(account, resource: "schedule_events", action: :create, params: { recommendation: attrs.to_h })
          selected = ids.map { |id| requirements.by_pk_with_stream(id).first }
          fail_invalid.call if selected.any?(&:nil?)
          first = selected.first
          stream = first.curriculum_stream
          activity = first.activity_type
          fail_invalid.call unless [activity&.name, activity&.short_name].compact.any? { |name| name.match?(/лек|lecture/i) }
          teachers = Array(attrs[:teacher_on_kafedra_ids]).map(&:to_i).uniq.sort
          room_id = attrs[:room_id].to_i
          extras = Array(attrs[:event_room_ids]).map(&:to_i).uniq.sort
          day = Integer(attrs[:day_of_week], exception: false)
          slot = Integer(attrs[:time_slot_id], exception: false)
          week = Integer(attrs[:week_type_id], exception: false)
          week_code = week && weeks.by_pk(week).first&.fetch(:code, nil).to_s
          fail_invalid.call unless day && (1..6).cover?(day) && slot&.positive? && week&.positive? &&
            %w[both odd even].include?(week_code) && attrs[:specific_date].to_s.empty? && attrs[:subgroup_number].to_i.zero? &&
            teachers.any? && teachers.all?(&:positive?) && room_id.positive? && !extras.include?(room_id)
          assigned = assignments.for_requirements(requirement_ids: ids)
          group_ids = selected.map { |item| item.curriculum_stream.group_semester_id }
          fail_invalid.call unless group_ids.uniq.size == group_ids.size
          selected.each do |item|
            group_stream = item.curriculum_stream
            fail_invalid.call unless item.activity_type_id == first.activity_type_id && item.hours_per_event == first.hours_per_event &&
              group_stream.subject_id == stream.subject_id && group_stream.kafedra_id == stream.kafedra_id &&
              group_stream.student_group_semester.semester_id == stream.student_group_semester.semester_id
            rows = Array(assigned[item.id])
            allowed_teachers = rows.map { |row| row.teacher_on_kafedra_id.to_i }
            allowed_rooms = room_refs.where(teaching_assignment_id: rows.map(&:id)).to_a.map { |row| row[:room_id].to_i }
            fail_invalid.call unless (teachers - allowed_teachers).empty? && ([room_id, *extras] - allowed_rooms).empty?
          end
          candidates = repo.matching_stream_candidate_ids(requirement: first, day:, time_slot_id: slot, week_type_id: week, room_id:)
          source_id = candidates.find do |id|
            event_teachers.ids_for_event(id).sort == teachers && event_rooms.ids_for_event(id).sort == extras
          end
          return dispatch("/admin/schedule_events/from_recommendation", "POST", { recommendation: attrs.to_h }, env, authorization, index) unless source_id

          extend_stream({ id: source_id, attributes: { load_requirement_ids: ids } }, env, authorization, account, index)
        end

        # A copy at the same time joins an existing shared lecture. Temporarily
        # release only its own resources under the outer placement lock; all target
        # creations still pass normal authorization, budget and occupancy checks.
        def extend_stream(command, env, authorization, account, index)
          source = repo.load_one_for_update(command[:id].to_i)
          invalid = -> { raise FailedCommand.new(422, { errors: { stream: ["incompatible workload or assignments"] } }, index) }
          invalid.call unless source && source[:status] != "cancelled" && source[:specific_date].nil?
          source_requirement = requirements.by_pk_with_stream(source[:load_requirement_id]).first
          ids = Array(command.dig(:attributes, :load_requirement_ids)).map(&:to_i).uniq
          invalid.call if ids.empty? || ids.size > 100
          teacher_ids = event_teachers.ids_for_event(source[:id])
          room_ids = [source[:room_id], *event_rooms.ids_for_event(source[:id])].compact
          invalid.call if teacher_ids.empty? || room_ids.empty?
          target_requirements = ids.map { |id| requirements.by_pk_with_stream(id).first }
          assigned = assignments.for_requirements(requirement_ids: ids)
          target_requirements.each do |requirement|
            invalid.call unless requirement && requirement.activity_type_id == source_requirement.activity_type_id &&
              requirement.curriculum_stream.subject_id == source_requirement.curriculum_stream.subject_id &&
              requirement.curriculum_stream.kafedra_id == source_requirement.curriculum_stream.kafedra_id &&
              requirement.curriculum_stream.student_group_semester.semester_id == source_requirement.curriculum_stream.student_group_semester.semester_id
            rows = Array(assigned[requirement.id])
            allowed_teachers = rows.map { |row| row.teacher_on_kafedra_id.to_i }
            allowed_rooms = room_refs.where(teaching_assignment_id: rows.map(&:id)).to_a.map { |row| row[:room_id].to_i }
            invalid.call unless (teacher_ids - allowed_teachers).empty? && (room_ids - allowed_rooms).empty?
          end
          originals = repo.batch_events(source[:id])
          originals.each { |event| authorizer.authorize!(account, resource: "schedule_events", action: :update, id: event.id) }
          original_requirements = originals.map { |event| requirements.by_pk_with_stream(event.load_requirement_id).first }
          invalid.call if original_requirements.any?(&:nil?)
          originals.zip(original_requirements).each do |event, requirement|
            stream = requirement.curriculum_stream
            invalid.call unless event.status != "cancelled" && event.day_of_week == source[:day_of_week] &&
              event.time_slot_id == source[:time_slot_id] && event.week_type_id == source[:week_type_id] &&
              event.specific_date.nil? && event.subgroup_number.to_i == source[:subgroup_number].to_i && event.room_id == source[:room_id] &&
              event_teachers.ids_for_event(event.id).sort == teacher_ids.sort &&
              event_rooms.ids_for_event(event.id).sort == event_rooms.ids_for_event(source[:id]).sort &&
              requirement.activity_type_id == source_requirement.activity_type_id &&
              requirement.hours_per_event == source_requirement.hours_per_event &&
              stream.subject_id == source_requirement.curriculum_stream.subject_id &&
              stream.kafedra_id == source_requirement.curriculum_stream.kafedra_id
          end
          existing_groups = original_requirements.map { |requirement| requirement.curriculum_stream.group_semester_id }
          target_groups = target_requirements.map { |requirement| requirement.curriculum_stream.group_semester_id }
          invalid.call unless target_groups.uniq.size == target_groups.size && (existing_groups & target_groups).empty?
          # Capacity must include the original groups as well as the new groups.
          capacity = rooms.capacities_for(room_ids).values
          students = (original_requirements + target_requirements).uniq { |item| item.curriculum_stream.group_semester_id }
            .sum { |item| item.curriculum_stream.student_group_semester.students_now.to_i }
          if capacity.any? && capacity.none?(&:nil?) && capacity.sum(&:to_i) < students
            raise FailedCommand.new(422, { errors: { room_capacity: ["insufficient capacity"] } }, index)
          end
          originals.each do |event|
            dispatch("/admin/schedule_events/#{event.id}", "PATCH", { schedule_event: { status: "cancelled" } }, env, authorization, index)
          end
          week_code = weeks.by_pk(source[:week_type_id]).first[:code]
          result = dispatch("/admin/schedule_events/from_recommendation", "POST", { recommendation: {
            day_of_week: source[:day_of_week], time_slot_id: source[:time_slot_id], call_number: 0,
            week_type_id: source[:week_type_id], week_type_code: week_code,
            room_id: source[:room_id], event_room_ids: room_ids.reject { |id| id == source[:room_id] },
            teacher_on_kafedra_ids: teacher_ids, load_requirement_ids: ids, subgroup_number: source[:subgroup_number]
          } }, env, authorization, index)
          created_id = Array(result["data"]).first&.fetch("id", nil).to_i
          created = repo.load_one_for_update(created_id)
          invalid.call unless created
          originals.each do |event|
            repo.update(event.id, status: event.status, event_batch_id: created[:event_batch_id])
            semester_id = notify.semester_id_for(event.load_requirement_id)
            notify.enqueue_for(load_requirement_id: event.load_requirement_id, semester_id:, change: :updated) if semester_id
          end
          result
        end

        def valid_command?(command)
          return false unless command.respond_to?(:[]) && ROUTES.key?(command[:operation].to_s)
          return false unless %w[create stream shared].include?(command[:operation].to_s) || Integer(command[:id], exception: false)&.positive?
          command[:operation].to_s == "delete" || command[:attributes].is_a?(Hash)
        end
      end
    end
  end
end
