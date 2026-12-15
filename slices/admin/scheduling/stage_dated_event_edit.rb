# frozen_string_literal: true

require "json"
require "net/http"
require "set"
require "uri"

module Admin
  module Scheduling
    # Stages a move/room correction for one dated occurrence. It writes no transfer
    # until the administrator publishes the reviewed generation proposal.
    class StageDatedEventEdit < Admin::Operation
      include Deps[
        runs: "repos.schedule_generation_run_repo",
        event_repo: "repos.schedule_event_repo",
        builder: "scheduling.build_generation_snapshot",
        semester_periods: "relations.student_group_semester_periods"
      ]
      include Dry::Monads[:result]

      def call(
        run_id:, requested_by_account_id:, event_id:, expected_revision:, source_date:, new_date:, slot:, room:,
        subgroup:
      )
        run = runs.fetch_for_requester(run_id, requested_by_account_id:)
        throw_failure(Failure([:not_found, "Generation run not found"])) unless run
        throw_failure(Failure([:not_editable, "Generation run is not ready for editing"])) unless run.status == "proposed"
        throw_failure(Failure([:revision_conflict, "Generation run changed; reload before editing"])) unless run.revision.to_i == expected_revision.to_i

        snapshot = current_snapshot(run)
        throw_failure(Failure([:stale_source, "Scheduling data changed after this proposal was generated"])) unless
          Scheduling::SnapshotDigest.call(snapshot) == run.source_digest

        proposal = json_array(run.proposal)
        replacement = staged_placement(snapshot, event_id:, source_date:, new_date:, slot:, room:, subgroup:)
        proposal.reject! do |row|
          row["action"] == "move_dated_occurrence" &&
            row["source_schedule_event_ids"].to_a.map(&:to_s).include?(event_id.to_s) &&
            row["source_date"].to_s == source_date.to_s
        end
        replacement.delete("_remove_dated_edit") || proposal << replacement
        findings = analyze(snapshot.merge(sandbox_proposal: proposal))
        throw_failure(Failure([:validation_unavailable, "Final schedule validation failed"])) unless findings
        findings.concat(Array(run.findings).select { |finding| finding["code"] == "UNPLACED_REQUIRED_LESSON" })

        event_repo.with_placement_lock do
          runs.transaction do
            locked = runs.lock_for_update(run_id, requested_by_account_id:)
            raise Abort, Failure([:not_editable, "Generation run is not ready for editing"]) unless locked&.status == "proposed"
            raise Abort, Failure([:revision_conflict, "Generation run changed; reload before editing"]) unless locked.revision.to_i == expected_revision.to_i

            latest_snapshot = current_snapshot(locked)
            unless Scheduling::SnapshotDigest.call(latest_snapshot) == locked.source_digest
              raise Abort, Failure([:stale_source, "Scheduling data changed after this proposal was generated"])
            end
            changed = runs.update_proposal(id: run_id, requested_by_account_id:, expected_revision:, proposal:, findings:)
            raise Abort, Failure([:revision_conflict, "Generation run changed; reload before editing"]) unless changed
          end
        end

        { id: run_id, status: "proposed", revision: expected_revision.to_i + 1,
          proposal:, findings:, error_count: findings.count { |finding| finding["severity"].to_s == "error" } }
      rescue Abort => error
        throw_failure(error.result)
      rescue BuildGenerationSnapshot::Unsupported => error
        throw_failure(Failure([:stale_source, error.code]))
      rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, SocketError, IOError, JSON::ParserError
        throw_failure(Failure([:validation_unavailable, "Final schedule validation failed"]))
      rescue KeyError, ArgumentError, TypeError
        throw_failure(Failure([:invalid_placement, "The dated schedule change is invalid"]))
      end

      private

      class Abort < StandardError
        attr_reader :result

        def initialize(result)
          @result = result
          super(result.failure.to_s)
        end
      end

      def current_snapshot(run)
        builder.call(scope_type: run.scope_type, faculty_id: run.faculty_id, semester_id: run.semester_id)
      end

      def staged_placement(snapshot, event_id:, source_date:, new_date:, slot:, room:, subgroup:)
        event_id = Integer(event_id, 10)
        source_date = parse_date(source_date)
        new_date = parse_date(new_date)
        throw_failure(Failure([:invalid_placement, "Choose a valid date and lesson period"])) unless
          snapshot.fetch(:time_slots).any? { |row| row[:key].to_s == slot.to_s }

        events = Array(snapshot[:published_lessons])
        source = events.find do |row|
          row[:schedule_event_id].to_i == event_id && row[:date].to_s == source_date.iso8601 && row[:in_scope] && row[:dated]
        end
        throw_failure(Failure([:event_not_editable, "This dated occurrence is outside the draft or no longer exists"])) unless source
        batch_events = event_repo.batch_events(event_id)
        throw_failure(Failure([:event_not_editable, "Shared lesson occurrences must be reviewed as one batch"])) unless
          batch_events.map { |row| row[:id].to_i }.sort == [event_id]

        requirements = Array(snapshot[:requirements]).to_h { |row| [row[:key].to_s, row] }
        linked = Array(source[:requirements] || source[:requirement]).map(&:to_s).uniq.filter_map { |key| requirements[key] }
        throw_failure(Failure([:event_not_editable, "The occurrence workload is outside this draft"])) if linked.empty?
        subgroup = Integer(subgroup)
        allowed_subgroups = linked.map { |row| Array(row[:subgroups]).map(&:to_i) }
          .reduce { |shared, values| shared & values } || []
        throw_failure(Failure([:invalid_placement, "Choose a subgroup supported by every workload in this lesson"])) unless
          allowed_subgroups.include?(subgroup)
        requirement = linked.first
        group_semester_id = requirement.fetch(:group).to_i
        semester_range = semester_periods.where(student_group_semester_id: group_semester_id, period_kind: "semester").one
        start_date = value(semester_range, :start_date)
        end_date = value(semester_range, :end_date)
        throw_failure(Failure([:invalid_placement, "Choose a date inside the teaching semester"])) unless
          start_date && end_date && new_date.between?(start_date, end_date)

        target_slot = snapshot.fetch(:time_slots).find { |row| row[:key].to_s == slot.to_s }
        room_key = room.to_s == "none" ? nil : room.to_s
        eligible_sets = linked.map { |row| Array(row[:eligible_rooms]).map(&:to_s) }
        eligible_rooms = eligible_sets.first.select { |candidate| eligible_sets.drop(1).all? { |allowed| allowed.include?(candidate) } }
        current_room = source[:room]&.to_s
        if room_key && room_key != current_room && !eligible_rooms.include?(room_key)
          throw_failure(Failure([:invalid_placement, "Choose an assigned room or leave the occurrence without a room"]))
        end
        room_info = snapshot.fetch(:rooms).find { |row| row[:key].to_s == room_key } if room_key
        group_keys = Array(source[:group_keys] || source[:group]).map(&:to_s).uniq
        group_labels = group_keys.filter_map do |key|
          snapshot.fetch(:groups).find { |row| row[:key].to_s == key }&.dig(:label)
        end
        teacher_ids = Array(source[:teachers]).map(&:to_s).uniq
        teacher_labels = snapshot.fetch(:teachers).to_h { |row| [row[:key].to_s, row[:label].to_s] }
        week_type = effective_week_type(new_date, group_semester_id)
        existing_room_ids = Array(source[:rooms]).map(&:to_s).reject do |room_id|
          source[:room] && room_id == source[:room].to_s
        end
        source_keys = [source[:key].to_s]
        placement = {
          "key" => "dated-#{event_id}-#{source_date.iso8601}",
          "action" => "move_dated_occurrence",
          "source_schedule_event_ids" => [event_id.to_s],
          "source_transfer_ids" => Array(source[:transfer_id]).compact.map(&:to_s),
          "source_lesson_keys" => source_keys,
          "source_date" => source_date.iso8601,
          "source_weekday" => source[:weekday].to_s,
          "requirements" => linked.map { |row| row[:key].to_s },
          "requirement" => requirement[:key].to_s,
          "group_keys" => group_keys.empty? ? [requirement[:group].to_s] : group_keys,
          "teachers" => teacher_ids,
          "teacher_labels" => teacher_ids.filter_map { |id| teacher_labels[id] },
          "subject" => linked.map { |row| row[:subject].to_s }.uniq.join(" · "),
          "activity" => "Разовое занятие",
          "group_label" => group_labels.uniq.join(", "),
          "weekday" => %w[sunday monday tuesday wednesday thursday friday saturday].fetch(new_date.cwday),
          "slot" => slot.to_s,
          "slot_label" => "Пара #{target_slot.fetch(:number)} · #{target_slot.fetch(:start)}–#{target_slot.fetch(:end)}",
          "week_type" => week_type,
          "date" => new_date.iso8601,
          "dated" => true,
          "room" => room_key,
          "subgroup" => subgroup,
          "template_subgroup" => source[:template_subgroup].to_i,
          "room_label" => room_info && room_info[:label].to_s,
          "rooms" => [room_key, *existing_room_ids].compact.uniq,
          "lesson_label" => [linked.map { |row| row[:subject].to_s }.uniq.join(" · "),
                              group_labels.map { |key| snapshot.fetch(:groups).find { |row| row[:key].to_s == key }&.dig(:label) }.compact.uniq.join(", ")]
            .reject(&:empty?).join(" · ")
        }
        if new_date == source_date && slot.to_s == source[:slot].to_s && room_key == current_room && subgroup == source[:subgroup].to_i
          placement["_remove_dated_edit"] = true
        end
        placement
      end

      def effective_week_type(date, group_semester_id)
        period = semester_periods.where(
          student_group_semester_id: group_semester_id,
          period_kind: APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS
        ).to_a.find do |row|
          value(row, :start_date)&.then { |first| date >= first } &&
            value(row, :end_date)&.then { |last| date <= last }
        end
        kind = value(period, :period_kind).to_s if period
        APIGeteway::WeekParity.codes_for_period(date, kind).first.to_s
      end

      def parse_date(value)
        value.is_a?(Date) ? value : Date.iso8601(value.to_s)
      end

      def value(row, key)
        row.respond_to?(:[]) ? (row[key] || row[key.to_s]) : nil
      end

      def analyze(snapshot)
        base = URI((ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.scheduler_url : ENV.fetch("SCHEDULER_URL", "http://scheduler:8100")))
        uri = base + "/v1/analyze"
        request = Net::HTTP::Post.new(uri)
        request["Content-Type"] = "application/json"
        request.body = JSON.generate(snapshot)
        response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                   open_timeout: 5, read_timeout: 20, write_timeout: 10) { |http| http.request(request) }
        return nil unless response.code.to_i == 200

        findings = JSON.parse(response.body)["findings"]
        findings if findings.is_a?(Array)
      end

      def json_array(value)
        value = JSON.parse(value) if value.is_a?(String)
        value.is_a?(Array) ? value : []
      end
    end
  end
end
