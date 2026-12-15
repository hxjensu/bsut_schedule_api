# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module Admin
  module Scheduling
    class PlaceUnplacedLesson < Admin::Operation
      include Deps[
        runs: "repos.schedule_generation_run_repo",
        event_repo: "repos.schedule_event_repo",
        builder: "scheduling.build_generation_snapshot"
      ]
      include Dry::Monads[:result]

      DAYS = %w[monday tuesday wednesday thursday friday saturday].freeze

      class Abort < StandardError
        attr_reader :result

        def initialize(result)
          @result = result
          super(result.failure.to_s)
        end
      end

      def call(
        run_id:, requested_by_account_id:, requirement_key:, ordinal:, subgroup:, expected_revision:, weekday:, slot:,
        room:, week_type:
      )
        run = runs.fetch_for_requester(run_id, requested_by_account_id:)
        throw_failure(Failure([:not_found, "Generation run not found"])) unless run
        throw_failure(Failure([:not_editable, "Generation run is not ready for editing"])) unless run.status == "proposed"
        throw_failure(Failure([:revision_conflict, "Generation run changed; reload before editing"])) unless run.revision.to_i == expected_revision.to_i

        snapshot = current_snapshot(run)
        throw_failure(Failure([:stale_source, "Scheduling data changed after this proposal was generated"])) unless
          Scheduling::SnapshotDigest.call(snapshot) == run.source_digest

        proposal = json_array(run.proposal)
        requirement_key = requirement_key.to_s
        ordinal = Integer(ordinal)
        subgroup = Integer(subgroup)
        unit_finding = Array(run.findings).find do |finding|
          finding["code"] == "UNPLACED_REQUIRED_LESSON" &&
            Array(finding["lesson_units"]).any? do |unit|
              unit["requirement"].to_s == requirement_key && unit["ordinal"].to_i == ordinal && unit["subgroup"].to_i == subgroup
            end
        end
        throw_failure(Failure([:unplaced_lesson_not_found, "This lesson is no longer unplaced in the proposal"])) unless unit_finding

        raise ArgumentError unless DAYS.include?(weekday.to_s)
        time_slot = Array(snapshot[:time_slots]).find { |item| item[:key].to_s == slot.to_s }
        raise ArgumentError unless time_slot

        solver_requirement = Array(snapshot[:solver_requirements]).find do |item|
          item[:key].to_s == requirement_key || Array(item[:requirement_keys]).map(&:to_s).include?(requirement_key)
        end
        requirement = Array(snapshot[:requirements]).find { |item| item[:key].to_s == requirement_key }
        raise KeyError unless solver_requirement && requirement
        unit = Array(solver_requirement[:lesson_units]).find do |item|
          item[:ordinal].to_i == ordinal && item[:subgroup].to_i == subgroup
        end
        raise KeyError unless unit

        allowed_weeks = Array(unit[:week_types]).map(&:to_s)
        week_type = week_type.to_s
        throw_failure(Failure([:invalid_placement, "Choose a week type supported by this lesson unit"])) unless allowed_weeks.include?(week_type)

        room_key = room.to_s == "none" ? nil : room.to_s
        eligible_rooms = Array(solver_requirement[:eligible_rooms]).map(&:to_s)
        if eligible_rooms.any? && (room_key.nil? || !eligible_rooms.include?(room_key))
          throw_failure(Failure([:invalid_placement, "Choose one of the rooms assigned to this workload"]))
        end
        if eligible_rooms.empty? && room_key
          throw_failure(Failure([:invalid_placement, "This workload has no assigned room; leave the room unassigned"]))
        end
        if room_key && !Array(snapshot[:rooms]).any? { |item| item[:key].to_s == room_key }
          throw_failure(Failure([:invalid_placement, "The selected room is no longer available"]))
        end

        teacher_labels = Array(snapshot[:teachers]).to_h { |item| [item[:key].to_s, item[:label].to_s] }
        room_info = Array(snapshot[:rooms]).find { |item| item[:key].to_s == room_key } if room_key
        requirement_keys = Array(solver_requirement[:requirement_keys])
        requirement_keys = [requirement_key] if requirement_keys.empty?
        proposal_key = "manual-#{requirement_key}-#{ordinal}-s#{subgroup}"
        throw_failure(Failure([:invalid_placement, "This lesson unit already has a proposal row"])) if
          proposal.any? { |item| item["key"].to_s == proposal_key }

        proposal << {
          "key" => proposal_key,
          "requirement" => requirement_key,
          "requirements" => requirement_keys,
          "weekday" => weekday.to_s,
          "slot" => slot.to_s,
          "room" => room_key,
          "week_type" => week_type,
          "lesson_unit_ordinal" => ordinal,
          "subgroup" => subgroup,
          "group_label" => solver_requirement[:group_label] || solver_requirement[:group_labels]&.join(" / ") || "Группа",
          "subject" => requirement[:subject].to_s,
          "activity" => requirement[:activity].to_s,
          "teachers" => Array(solver_requirement[:teachers]).map { |key| teacher_labels.fetch(key.to_s, "Имя не указано") },
          "slot_label" => "Пара #{time_slot.fetch(:number)} · #{time_slot.fetch(:start)}–#{time_slot.fetch(:end)}",
          "room_label" => room_info && room_info[:label].to_s
        }

        findings = analyze(snapshot.merge(sandbox_proposal: proposal))
        throw_failure(Failure([:validation_unavailable, "Final schedule validation failed"])) unless findings
        remaining_unplaced = Array(run.findings).select do |finding|
          next false unless finding["code"] == "UNPLACED_REQUIRED_LESSON"

          Array(finding["lesson_units"]).any? do |item|
            item["requirement"].to_s != requirement_key || item["ordinal"].to_i != ordinal || item["subgroup"].to_i != subgroup
          end
        end
        findings.concat(remaining_unplaced)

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
        throw_failure(Failure([:invalid_placement, "The unplaced lesson selection is invalid"]))
      end

      private

      def current_snapshot(run)
        builder.call(scope_type: run.scope_type, faculty_id: run.faculty_id, semester_id: run.semester_id)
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

        document = JSON.parse(response.body)
        findings = document["findings"]
        findings if findings.is_a?(Array)
      end

      def json_array(value)
        value = JSON.parse(value) if value.is_a?(String)
        value.is_a?(Array) ? value : []
      end
    end
  end
end
