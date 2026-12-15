# frozen_string_literal: true

require "json"
require "set"

module Admin
  module Actions
    module Schedule
      class GenerationRunsShow < Admin::Action
          authorize_as resource: "schedule_generation_runs", action: :read

          include Deps[
            jobs: "repos.schedule_generation_run_repo",
            event_repo: "repos.schedule_event_repo",
            validation_contract: "contracts.schedule.generation_runs.show_contract"
          ]

          def handle(request, response)
            return unless validate_or_render(validation_contract, request.params.to_h, response)

            run = jobs.fetch_for_requester(request.params[:id], requested_by_account_id: current_account.id)
            return render_json(response, { error: "generation run not found" }, status: 404) unless run

            snapshot = run.snapshot.is_a?(String) ? JSON.parse(run.snapshot) : run.snapshot
            proposal_rows = run.proposal.is_a?(String) ? JSON.parse(run.proposal) : run.proposal
            week_labels = { "both" => "Каждую неделю", "even" => "Чётная неделя", "odd" => "Нечётная неделя" }
            requirements = Array(snapshot["requirements"]).to_h { |row| [row["key"].to_s, row] }
            groups = Array(snapshot["groups"]).to_h { |row| [row["key"].to_s, row] }
            teachers = Array(snapshot["teachers"]).to_h { |row| [row["key"].to_s, row["label"].to_s] }
            rooms = Array(snapshot["rooms"])
            existing_events = Array(snapshot["published_lessons"])
              .select { |row| row["key"].to_s.match?(/\A\d+\z/) && row["dated"] != true }
              .group_by do |row|
                batch_id = row["event_batch_id"].to_s
                batch_id.empty? ? row["key"].to_s : batch_id
              end
              .filter_map do |_batch_key, batch|
                requirement_keys = batch.map { |row| row["requirement"].to_s }.uniq
                linked = requirement_keys.filter_map { |key| requirements[key] }
                next if linked.empty? || linked.length != requirement_keys.length
                next unless batch.all? do |row|
                  row["weekday"] == batch.first["weekday"] && row["slot"].to_s == batch.first["slot"].to_s &&
                    row["week_type"] == batch.first["week_type"] && row["subgroup"].to_i == batch.first["subgroup"].to_i
                end

                eligible = linked.map { |row| Array(row["eligible_rooms"]).map(&:to_s) }
                common_rooms = eligible.first.select { |key| eligible.drop(1).all? { |allowed| allowed.include?(key) } }
                current_room = rooms.find { |room| room["key"].to_s == batch.first["room"].to_s }
                current_room = current_room&.dup
                current_room["label"] = "#{current_room['label']} · текущее назначение" if current_room && !common_rooms.include?(current_room["key"].to_s)
                group_labels = batch.flat_map { |row| Array(row["group_keys"] || row["group"]).map(&:to_s) }
                  .uniq.filter_map { |key| groups[key]&.fetch("label", nil) }
                teacher_labels = batch.flat_map { |row| Array(row["teachers"]).map(&:to_s) }.uniq.filter_map { |key| teachers[key] }
                subgroups = linked.map { |requirement| Array(requirement["subgroups"]).map(&:to_i) }
                  .reduce { |shared, values| shared & values } || []
                {
                  event_id: batch.map { |row| row["key"].to_s }.min_by(&:to_i),
                  source_event_ids: batch.map { |row| row["key"].to_s }.sort_by(&:to_i),
                  requirements: requirement_keys.sort,
                  weekday: batch.first["weekday"], slot: batch.first["slot"].to_s,
                  room: batch.first["room"], week_type: batch.first["week_type"],
                  week_types: (batch.first["week_type"] == "both" ? ["both"] : %w[even odd]).map do |code|
                    { key: code, label: week_labels.fetch(code) }
                  end,
                  subgroup: batch.first["subgroup"].to_i,
                  subgroups: subgroups,
                  subject: linked.map { |row| row["subject"].to_s }.uniq.join(" · "),
                  group_label: group_labels.uniq.join(", "), teachers: teacher_labels,
                  eligible_rooms: rooms.select { |room| common_rooms.include?(room["key"].to_s) },
                  current_room:
                }
              end
            dated_events = Array(snapshot["published_lessons"]).filter_map do |row|
              next unless row["in_scope"] == true && row["dated"] == true && row["schedule_event_id"].to_s.match?(/\A\d+\z/)
              event_id = row["schedule_event_id"].to_s
              next unless event_repo.batch_events(Integer(event_id, 10)).map { |event| event[:id].to_i } == [event_id.to_i]

              requirement_keys = Array(row["requirements"] || row["requirement"]).map(&:to_s).uniq
              linked = requirement_keys.filter_map { |key| requirements[key] }
              next if linked.empty? || linked.length != requirement_keys.length
              next unless row["key"].to_s.start_with?("transfer-") || row["specific_date"].present?

              eligible = linked.map { |requirement| Array(requirement["eligible_rooms"]).map(&:to_s) }
              common = eligible.first.select { |key| eligible.drop(1).all? { |allowed| allowed.include?(key) } }
              current_room = rooms.find { |room| room["key"].to_s == row["room"].to_s }&.dup
              current_room["label"] = "#{current_room['label']} · текущее назначение" if
                current_room && !common.include?(current_room["key"].to_s)
              room_options = rooms.select { |room| common.include?(room["key"].to_s) }
              if current_room && room_options.none? { |room| room["key"].to_s == current_room["key"].to_s }
                room_options << current_room
              end
              { event_id:, source_date: row["date"], lesson_key: row["key"], transfer_id: row["transfer_id"],
                weekday: row["weekday"], slot: row["slot"].to_s, room: row["room"], subject: linked.map { |item| item["subject"].to_s }.uniq.join(" · "),
                group_label: Array(row["group_keys"] || row["group"]).map(&:to_s).uniq.filter_map { |key| groups[key]&.fetch("label", nil) }.join(", "),
                teachers: Array(row["teachers"]).map(&:to_s).uniq.filter_map { |key| teachers[key] },
                subgroup: row["subgroup"].to_i,
                subgroups: linked.map { |requirement| Array(requirement["subgroups"]).map(&:to_i) }
                  .reduce { |shared, values| shared & values } || [],
                eligible_rooms: room_options }
            end.uniq { |event| [event[:event_id], event[:source_date]] }
            edit_options = {
              weekdays: [
                { key: "monday", label: "Понедельник" }, { key: "tuesday", label: "Вторник" },
                { key: "wednesday", label: "Среда" }, { key: "thursday", label: "Четверг" },
                { key: "friday", label: "Пятница" }, { key: "saturday", label: "Суббота" }
              ],
              time_slots: Array(snapshot["time_slots"]).map do |slot|
                { key: slot["key"], label: "Пара #{slot['number']} · #{slot['start']}–#{slot['end']}" }
              end,
              rooms_by_requirement: Array(snapshot["requirements"]).to_h do |requirement|
                room_keys = Array(requirement["eligible_rooms"]).map(&:to_s).to_set
                [requirement["key"].to_s,
                 Array(snapshot["rooms"]).select { |room| room_keys.include?(room["key"].to_s) }
                   .map { |room| { key: room["key"].to_s, label: room["label"].to_s } }]
              end,
              week_types_by_proposal: Array(proposal_rows).to_h do |placement|
                requirement_key = placement["requirement"].to_s
                requirement = Array(snapshot["requirements"]).find { |row| row["key"].to_s == requirement_key }
                units = Array(requirement && requirement["lesson_units"])
                prefix = "generated-#{requirement_key}-"
                ordinal = placement["lesson_unit_ordinal"].to_i
                ordinal = placement["key"].to_s.delete_prefix(prefix).to_i if ordinal.zero?
                lesson_unit = units.find { |unit| unit["ordinal"].to_i == ordinal }
                codes = Array(lesson_unit && lesson_unit["week_types"])
                codes = [placement["week_type"].to_s] if codes.empty?
                [placement["key"].to_s, codes.uniq.filter_map do |code|
                  code = code.to_s
                  { key: code, label: week_labels[code] } if week_labels.key?(code)
                end]
              end,
              week_types_by_unplaced: Array(run.findings).select { |finding| finding["code"] == "UNPLACED_REQUIRED_LESSON" }
                .flat_map { |finding| Array(finding["lesson_units"]) }.to_h do |unit|
                  requirement_key = unit["requirement"].to_s
                  solver_requirement = Array(snapshot["solver_requirements"]).find do |row|
                    row["key"].to_s == requirement_key || Array(row["requirement_keys"]).map(&:to_s).include?(requirement_key)
                  end
                  lesson_unit = Array(solver_requirement && solver_requirement["lesson_units"]).find do |item|
                    item["ordinal"].to_i == unit["ordinal"].to_i && item["subgroup"].to_i == unit["subgroup"].to_i
                  end
                  codes = Array(lesson_unit && lesson_unit["week_types"])
                  key = "#{requirement_key}:#{unit['ordinal']}:#{unit['subgroup']}"
                  [key, codes.uniq.filter_map do |code|
                    code = code.to_s
                    { key: code, label: week_labels[code] } if week_labels.key?(code)
                  end]
                end,
              rooms_by_unplaced: Array(run.findings).select { |finding| finding["code"] == "UNPLACED_REQUIRED_LESSON" }
                .flat_map { |finding| Array(finding["lesson_units"]) }.to_h do |unit|
                  requirement_key = unit["requirement"].to_s
                  solver_requirement = Array(snapshot["solver_requirements"]).find do |row|
                    row["key"].to_s == requirement_key || Array(row["requirement_keys"]).map(&:to_s).include?(requirement_key)
                  end
                  eligible = Array(solver_requirement && solver_requirement["eligible_rooms"]).map(&:to_s).to_set
                  key = "#{requirement_key}:#{unit['ordinal']}:#{unit['subgroup']}"
                  [key, rooms.select { |room| eligible.include?(room["key"].to_s) }
                    .map { |room| { key: room["key"].to_s, label: room["label"].to_s } }]
                end,
              existing_events:,
              dated_events:
            }

            render_json(response, { data: {
              id: run.id, scope_type: run.scope_type, faculty_id: run.faculty_id, semester_id: run.semester_id,
              status: run.status, phase: run.phase, progress: run.progress, proposal: run.proposal,
              proposal_edit_options: edit_options,
              findings: run.findings, source_digest: run.source_digest, revision: run.revision,
              event_sequence: run.event_sequence, error_code: run.error_code,
              created_at: run.created_at&.iso8601, updated_at: run.updated_at&.iso8601
            } })
          end
      end
    end
  end
end
