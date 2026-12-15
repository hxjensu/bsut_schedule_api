# frozen_string_literal: true

require "json"
require "net/http"
require "set"
require "uri"

module Admin
  module Scheduling
    # Stages a recurring published event's placement in a generation run. The source
    # records stay untouched until PublishScheduleGeneration applies the accepted edit.
    class StageExistingEventEdit < Admin::Operation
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
        run_id:, requested_by_account_id:, event_id:, expected_revision:, weekday:, slot:, room:, week_type:,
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
        replacement = staged_placement(snapshot, event_id:, weekday:, slot:, room:, week_type:, subgroup:)
        replaced_ids = replacement.fetch("source_event_ids").to_set
        proposal.reject! do |row|
          row["action"] == "update_existing" &&
            (Array(row["source_event_ids"]).map(&:to_s).to_set & replaced_ids).any?
        end
        replacement.delete("_remove_existing_edit") || proposal << replacement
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
        throw_failure(Failure([:invalid_placement, "The edited published lesson is invalid"]))
      end

      private

      def current_snapshot(run)
        builder.call(scope_type: run.scope_type, faculty_id: run.faculty_id, semester_id: run.semester_id)
      end

      def staged_placement(snapshot, event_id:, weekday:, slot:, room:, week_type:, subgroup:)
        throw_failure(Failure([:invalid_placement, "Choose a valid weekday and lesson period"])) unless
          DAYS.include?(weekday.to_s) && snapshot.fetch(:time_slots).any? { |row| row[:key].to_s == slot.to_s }

        events = Array(snapshot[:published_lessons]).select { |row| row[:key].to_s.match?(/\A\d+\z/) }
        source = events.find { |row| row[:key].to_s == event_id.to_s }
        throw_failure(Failure([:event_not_editable, "The lesson is outside this draft or no longer exists"])) unless source
        throw_failure(Failure([:event_not_editable, "Dated lessons must be changed through the transfer workspace"])) if source[:dated]
        allowed_week_types = case source[:week_type].to_s
        when "both" then ["both"]
        when "even", "odd" then %w[even odd]
        else []
        end
        throw_failure(Failure([:invalid_placement, "Choose an alternating week type that preserves the assigned workload"])) unless
          allowed_week_types.include?(week_type.to_s)

        requirement_rows = Array(snapshot[:requirements]).to_h { |row| [row[:key].to_s, row] }
        batch_key = source[:event_batch_id].to_s
        related = if batch_key.empty?
          [source]
        else
          events.select { |row| row[:event_batch_id].to_s == batch_key }
        end
        allowed_requirement_keys = requirement_rows.keys.to_set
        related_requirement_keys = related.map { |row| row[:requirement].to_s }.uniq
        unless related_requirement_keys.all? { |key| allowed_requirement_keys.include?(key) }
          throw_failure(Failure([:event_not_editable, "This shared lesson extends outside the selected scheduling scope"]))
        end
        unless related.all? do |row|
          row[:weekday].to_s == source[:weekday].to_s && row[:slot].to_s == source[:slot].to_s &&
            row[:week_type].to_s == source[:week_type].to_s && row[:subgroup].to_i == source[:subgroup].to_i
        end
          throw_failure(Failure([:event_not_editable, "The shared lesson batch has inconsistent placements"]))
        end

        linked = related_requirement_keys.map { |key| requirement_rows.fetch(key) }
        subgroup = Integer(subgroup)
        allowed_subgroups = linked.map { |row| Array(row[:subgroups]).map(&:to_i) }
          .reduce { |shared, values| shared & values } || []
        throw_failure(Failure([:invalid_placement, "Choose a subgroup supported by every workload in this shared lesson"])) unless
          allowed_subgroups.include?(subgroup)
        room_key = room.to_s == "none" ? nil : room.to_s
        eligible_sets = linked.map { |row| Array(row[:eligible_rooms]).map(&:to_s) }
        eligible_rooms = eligible_sets.empty? ? [] : eligible_sets.first.select do |candidate|
          eligible_sets.drop(1).all? { |allowed| allowed.include?(candidate) }
        end
        keeping_existing_room = related.all? { |row| row[:room].to_s == room_key.to_s }
        if room_key && ((!eligible_rooms.include?(room_key) && !keeping_existing_room) || !snapshot.fetch(:rooms).any? { |row| row[:key].to_s == room_key })
          throw_failure(Failure([:invalid_placement, "Choose a room assigned to every lesson in this shared batch or leave it unassigned"]))
        end

        time_slot = snapshot.fetch(:time_slots).find { |row| row[:key].to_s == slot.to_s }
        room_info = snapshot.fetch(:rooms).find { |row| row[:key].to_s == room_key } if room_key
        source_ids = related.map { |row| row[:key].to_s }.sort
        requirement_keys = related_requirement_keys.sort
        additional_rooms = related.flat_map { |row| Array(row[:rooms]).drop(1).map(&:to_s) }.uniq
        if room_key && additional_rooms.include?(room_key)
          throw_failure(Failure([:invalid_placement, "The primary room cannot duplicate an additional room"]))
        end
        if room_key && additional_rooms.include?(room_key)
          throw_failure(Failure([:invalid_placement, "The primary room cannot duplicate an additional room"]))
        end
        edited_room_ids = [room_key, *additional_rooms].compact
        labels = snapshot.fetch(:groups).to_h { |row| [row[:key].to_s, row[:label].to_s] }
        subjects = linked.map { |row| row[:subject].to_s }.uniq
        teacher_labels = snapshot.fetch(:teachers).to_h { |row| [row[:key].to_s, row[:label].to_s] }
        group_label = related.flat_map { |row| Array(row[:group_keys] || row[:group]).map(&:to_s) }
          .uniq.filter_map { |key| labels[key] }.join(", ")

        placement = {
          "key" => "existing-#{source[:event_batch_id] || source[:key]}",
          "action" => "update_existing",
          "source_event_ids" => source_ids,
          "requirements" => requirement_keys,
          "subgroup_balance_keys" => (subgroup == source[:subgroup].to_i ? [] : requirement_keys),
          "requirement" => requirement_keys.first,
          "group_keys" => related.map { |row| Array(row[:group_keys] || row[:group]).map(&:to_s) }.flatten.uniq.sort,
          "teachers" => related.flat_map { |row| Array(row[:teachers]).map(&:to_s) }.uniq.sort,
          "teacher_labels" => related.flat_map { |row| Array(row[:teachers]).map(&:to_s) }.uniq.filter_map { |key| teacher_labels[key] },
          "subject" => subjects.join(" · "),
          "activity" => "Существующее занятие",
          "group_label" => group_label,
          "weekday" => weekday.to_s,
          "slot" => slot.to_s,
          "slot_label" => "Пара #{time_slot.fetch(:number)} · #{time_slot.fetch(:start)}–#{time_slot.fetch(:end)}",
          "week_type" => week_type.to_s,
          "subgroup" => subgroup,
          "room" => room_key,
          "room_label" => room_info && room_info[:label].to_s,
          "rooms" => edited_room_ids,
          "lesson_label" => [subjects.join(" · "), group_label].reject(&:empty?).join(" · ")
        }
        if weekday.to_s == source[:weekday].to_s && slot.to_s == source[:slot].to_s &&
            room_key == source[:room]&.to_s && week_type.to_s == source[:week_type].to_s && subgroup == source[:subgroup].to_i
          placement["_remove_existing_edit"] = true
        end
        placement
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
