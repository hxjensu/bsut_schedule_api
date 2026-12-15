# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module Admin
  module Scheduling
    class UpdateGenerationProposal < Admin::Operation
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

      def call(run_id:, requested_by_account_id:, proposal_key:, expected_revision:, weekday:, slot:, room:, week_type:)
        run = runs.fetch_for_requester(run_id, requested_by_account_id:)
        throw_failure(Failure([:not_found, "Generation run not found"])) unless run
        throw_failure(Failure([:not_editable, "Generation run is not ready for editing"])) unless run.status == "proposed"
        throw_failure(Failure([:revision_conflict, "Generation run changed; reload before editing"])) unless run.revision.to_i == expected_revision.to_i

        snapshot = current_snapshot(run)
        throw_failure(Failure([:stale_source, "Scheduling data changed after this proposal was generated"])) unless
          Scheduling::SnapshotDigest.call(snapshot) == run.source_digest

        proposal = json_array(run.proposal)
        index = proposal.index { |placement| placement.fetch("key").to_s == proposal_key.to_s }
        throw_failure(Failure([:proposal_row_not_found, "Proposal row no longer exists"])) unless index
        throw_failure(Failure([:invalid_placement, "Choose a valid weekday and lesson period"])) unless
          DAYS.include?(weekday.to_s) && snapshot.fetch(:time_slots).any? { |row| row[:key].to_s == slot.to_s }

        time_slot = snapshot.fetch(:time_slots).find { |row| row[:key].to_s == slot.to_s }
        requirement_keys = Array(proposal[index]["requirements"])
        requirement_keys = [proposal[index].fetch("requirement")] if requirement_keys.empty?
        requirement_keys = requirement_keys.map(&:to_s).uniq
        linked_requirements = snapshot.fetch(:requirements).select { |row| requirement_keys.include?(row[:key].to_s) }
        requirement = linked_requirements.find { |row| row[:key].to_s == proposal[index].fetch("requirement").to_s }
        raise KeyError unless requirement && linked_requirements.length == requirement_keys.length
        lesson_unit = lesson_unit_for(requirement, proposal[index])
        allowed_week_types = Array(lesson_unit && lesson_unit[:week_types])
        allowed_week_types = [proposal[index].fetch("week_type", "both")] if allowed_week_types.empty?
        week_code = week_type.to_s
        unless allowed_week_types.map(&:to_s).include?(week_code) && snapshot.fetch(:week_types).any? { |row| row[:code].to_s == week_code }
          throw_failure(Failure([:invalid_placement, "Choose a week parity supported by this lesson unit"]))
        end
        eligible_room_sets = linked_requirements.map { |row| Array(row[:eligible_rooms]).map(&:to_s) }
        eligible_rooms = eligible_room_sets.first.select do |room_key|
          eligible_room_sets.drop(1).all? { |room_keys| room_keys.include?(room_key) }
        end
        room_key = room.to_s == "none" ? nil : room.to_s
        if room_key && (!eligible_rooms.include?(room_key) || !snapshot.fetch(:rooms).any? { |item| item[:key].to_s == room_key })
          throw_failure(Failure([:invalid_placement, "Choose an assigned room or leave the room unassigned"]))
        end
        room_info = snapshot.fetch(:rooms).find { |item| item[:key].to_s == room_key } if room_key
        proposal[index] = proposal[index].merge(
          "weekday" => weekday.to_s,
          "slot" => slot.to_s,
          "week_type" => week_code,
          "slot_label" => "Пара #{time_slot.fetch(:number)} · #{time_slot.fetch(:start)}–#{time_slot.fetch(:end)}",
          "room" => room_key,
          "room_label" => room_info && room_info[:label].to_s
        )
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
        throw_failure(Failure([:invalid_placement, "The edited proposal row is invalid"]))
      end

      private

      def current_snapshot(run)
        builder.call(scope_type: run.scope_type, faculty_id: run.faculty_id, semester_id: run.semester_id)
      end

      def lesson_unit_for(requirement, placement)
        units = Array(requirement[:lesson_units])
        return nil if units.empty?

        ordinal = if placement["lesson_unit_ordinal"].present?
          placement["lesson_unit_ordinal"].to_i
        else
          prefix = "generated-#{requirement[:key]}-"
          placement.fetch("key").to_s.delete_prefix(prefix).to_i
        end
        unit = units.find { |candidate| candidate[:ordinal].to_i == ordinal }
        raise KeyError unless unit

        unit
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
