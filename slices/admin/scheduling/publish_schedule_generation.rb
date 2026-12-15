# frozen_string_literal: true

require "json"
require "net/http"
require "set"
require "uri"

module Admin
  module Scheduling
    class PublishScheduleGeneration < Admin::Operation
      include Deps[
        runs: "repos.schedule_generation_run_repo",
        event_repo: "repos.schedule_event_repo",
        builder: "scheduling.build_generation_snapshot",
        create_event: "scheduling.create_schedule_event_for_stream",
        event_transfers: "repos.event_transfer_repo",
        notify: "scheduling.notify_schedule_changed"
      ]
      include Dry::Monads[:result]

      DAYS = { "monday" => 1, "tuesday" => 2, "wednesday" => 3,
               "thursday" => 4, "friday" => 5, "saturday" => 6 }.freeze

      class Abort < StandardError
        attr_reader :result

        def initialize(result)
          @result = result
          super(result.failure.to_s)
        end
      end

      def call(run_id:, expected_revision:, accepted_keys:, actor_id:)
        run = runs.fetch(run_id)
        throw_failure(Failure([:not_found, "Generation run not found"])) unless run
        throw_failure(Failure([:not_publishable, "Generation run is not ready to publish"])) unless run.status == "proposed"
        throw_failure(Failure([:revision_conflict, "Generation run changed; reload before publishing"])) unless run.revision.to_i == expected_revision.to_i

        proposal = json_array(run.proposal)
        throw_failure(Failure([:empty_proposal, "There are no placements to publish"])) if proposal.empty?
        accepted_keys = Array(accepted_keys).map(&:to_s)
        if accepted_keys.empty? || accepted_keys.uniq.length != accepted_keys.length
          throw_failure(Failure([:invalid_selection, "Select one or more proposal rows to publish"]))
        end
        proposal_keys = proposal.map { |placement| placement.fetch("key").to_s }
        unless (accepted_keys - proposal_keys).empty?
          throw_failure(Failure([:invalid_selection, "The selection does not match this proposal revision"]))
        end
        selected_keys = accepted_keys.to_set
        selected = proposal.select { |placement| selected_keys.include?(placement.fetch("key").to_s) }
        remaining = proposal.reject { |placement| selected_keys.include?(placement.fetch("key").to_s) }

        snapshot = current_snapshot(run)
        throw_failure(Failure([:stale_source, "Scheduling data changed after this proposal was generated"])) unless
          Scheduling::SnapshotDigest.call(snapshot) == run.source_digest

        if unresolved_errors?(run.findings)
          throw_failure(Failure([:conflicts, "Resolve all proposal conflicts before publishing any placements"]))
        end

        findings = analyze(snapshot.merge(sandbox_proposal: selected))
        throw_failure(Failure([:validation_unavailable, "Final schedule validation failed"])) unless findings
        throw_failure(Failure([:conflicts, "Resolve schedule conflicts before publishing"])) if findings.any? { |finding| finding["severity"].to_s == "error" }

        published_count = event_repo.with_placement_lock do
          runs.transaction do
            locked = runs.lock_for_update(run_id)
            raise Abort, Failure([:not_publishable, "Generation run is not ready to publish"]) unless locked&.status == "proposed"
            raise Abort, Failure([:revision_conflict, "Generation run changed; reload before publishing"]) unless locked.revision.to_i == expected_revision.to_i

            latest_snapshot = current_snapshot(locked)
            unless Scheduling::SnapshotDigest.call(latest_snapshot) == locked.source_digest
              raise Abort, Failure([:stale_source, "Scheduling data changed after this proposal was generated"])
            end
            if unresolved_errors?(locked.findings)
              raise Abort, Failure([:conflicts, "Resolve all proposal conflicts before publishing any placements"])
            end

            audit_changes = selected.filter_map { |placement| audit_change(latest_snapshot, placement) }

            # Free the old cells first so the regular create operation can validate
            # new lessons against the accepted, updated timetable. A later failure
            # still rolls these edits back with the surrounding transaction.
            updated_count = selected.select { |placement| existing_edit?(placement) }
              .sum { |placement| apply_existing_edit(latest_snapshot, placement) }
            dated_count = selected.select { |placement| dated_edit?(placement) }
              .sum { |placement| apply_dated_edit(latest_snapshot, placement, actor_id:) }

            units = selected.reject { |placement| existing_edit?(placement) || dated_edit?(placement) }
              .map { |placement| recommendation(latest_snapshot, placement) }
            created_count = 0
            units.each do |unit|
              result = create_event.call(recommendation: unit)
              raise Abort, Failure([:placement_conflict, "A placement is no longer available"]) if result.failure?
              created_count += Array(result.value!).length
            end

            rebased_snapshot = current_snapshot(locked)
            remaining = rebase_lesson_units(remaining, rebased_snapshot)
            remaining_findings = if remaining.empty?
              []
            else
              analyze(rebased_snapshot.merge(sandbox_proposal: remaining)) ||
                raise(Abort, Failure([:validation_unavailable, "Final schedule validation failed"]))
            end
            total_published = progress_count(locked.progress) + created_count + updated_count + dated_count
            changed = runs.advance_publication(
              id: run_id, expected_revision:, remaining_proposal: remaining,
              snapshot: rebased_snapshot, source_digest: Scheduling::SnapshotDigest.call(rebased_snapshot),
              findings: remaining_findings, published_count: total_published
            )
            raise Abort, Failure([:revision_conflict, "Generation run changed; reload before publishing"]) unless changed

            { batch_count: created_count + updated_count + dated_count, created_count:, updated_count: updated_count + dated_count,
              published_count: total_published, remaining_count: remaining.length,
              status: (remaining.empty? ? "published" : "proposed"), audit_changes: }
          end
        end

        { id: run_id, status: published_count.fetch(:status), revision: expected_revision.to_i + 1,
          published_count: published_count.fetch(:published_count), batch_count: published_count.fetch(:batch_count),
          created_count: published_count.fetch(:created_count), updated_count: published_count.fetch(:updated_count),
          remaining_count: published_count.fetch(:remaining_count) }
      rescue Abort => error
        throw_failure(error.result)
      rescue BuildGenerationSnapshot::Unsupported => error
        throw_failure(Failure([:stale_source, error.code]))
      rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, SocketError, IOError, JSON::ParserError
        throw_failure(Failure([:validation_unavailable, "Final schedule validation failed"]))
      rescue KeyError, ArgumentError, TypeError
        throw_failure(Failure([:invalid_proposal, "The generated proposal contains an invalid placement"]))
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

      def recommendation(snapshot, placement)
        slot = snapshot.fetch(:time_slots).find { |row| row[:key].to_s == placement.fetch("slot").to_s }
        week = snapshot.fetch(:week_types).find { |row| row[:code].to_s == placement.fetch("week_type").to_s }
        requirement_keys = Array(placement["requirements"])
        requirement_keys = [placement.fetch("requirement")] if requirement_keys.empty?
        requirement_keys = requirement_keys.map(&:to_s).uniq
        requirements = snapshot.fetch(:requirements).select { |row| requirement_keys.include?(row[:key].to_s) }
        raise KeyError unless slot && week && requirements.length == requirement_keys.length
        raise KeyError unless DAYS.key?(placement.fetch("weekday").to_s)

        room_value = placement["room"]
        room_id = room_value.nil? || room_value.to_s.empty? ? nil : Integer(room_value, 10)

        Admin::Scheduling::Values::Recommendation.new(
          score: 0.0,
          day_of_week: DAYS.fetch(placement.fetch("weekday").to_s),
          time_slot_id: Integer(slot.fetch(:key), 10),
          call_number: slot.fetch(:number).to_i,
          week_type_id: Integer(week.fetch(:key), 10),
          week_type_code: week.fetch(:code).to_s,
          room_id:,
          teacher_on_kafedra_ids: Array(requirements.first[:teacher_on_kafedra_ids]).map { |id| Integer(id, 10) },
          group_semester_ids: requirements.map { |requirement| Integer(requirement.fetch(:group), 10) },
          load_requirement_ids: requirements.map { |requirement| Integer(requirement.fetch(:key), 10) },
          pair_event_id: nil,
          is_day_edge: false,
          week_type_recommendation: week[:code].to_s == "both" ? :both : :alternating_with_pair,
          subgroup_number: placement.fetch("subgroup", 0).to_i,
          specific_date: nil
        )
      end

      def existing_edit?(placement)
        placement["action"].to_s == "update_existing"
      end

      def dated_edit?(placement)
        placement["action"].to_s == "move_dated_occurrence"
      end

      # Keep an administrator-readable record of the exact accepted cell
      # edits. It deliberately contains scheduling coordinates only, not teacher or
      # student data. New placements are represented by their proposed destination.
      def audit_change(snapshot, placement)
        action = placement["action"].to_s
        after = {
          date: placement["date"], weekday: placement["weekday"], slot: placement["slot"],
          room: placement["room"], week_type: placement["week_type"], subgroup: placement["subgroup"]
        }.compact
        if action == "update_existing"
          ids = Array(placement["source_event_ids"]).map(&:to_s)
          before = snapshot.fetch(:published_lessons).select { |row| ids.include?(row[:key].to_s) }.map do |row|
            { event_id: row[:key].to_s, date: row[:date], weekday: row[:weekday], slot: row[:slot],
              room: row[:room], week_type: row[:week_type], subgroup: row[:subgroup] }.compact
          end
          { action:, event_ids: ids, before:, after: }
        elsif action == "move_dated_occurrence"
          id = Array(placement["source_schedule_event_ids"]).first&.to_s
          source = snapshot.fetch(:published_lessons).find { |row| row[:key].to_s == id }
          { action:, event_ids: [id].compact,
            before: source && [{ event_id: id, date: source[:date], weekday: source[:weekday], slot: source[:slot],
                                room: source[:room], week_type: source[:week_type], subgroup: source[:subgroup] }.compact],
            after: }
        else
          { action: "create", after: }
        end
      end

      def apply_dated_edit(snapshot, placement, actor_id:)
        raise KeyError unless Array(placement["source_schedule_event_ids"]).one?

        event_id = Integer(placement.fetch("source_schedule_event_ids").first, 10)
        source_date = Date.iso8601(placement.fetch("source_date").to_s)
        target_date = Date.iso8601(placement.fetch("date").to_s)
        source = snapshot.fetch(:published_lessons).find do |row|
          row[:schedule_event_id].to_i == event_id && row[:date].to_s == source_date.iso8601 && row[:dated]
        end
        raise KeyError unless source
        raise KeyError unless event_repo.batch_events(event_id).map { |row| row[:id].to_i } == [event_id]
        requirement_keys = Array(placement["requirements"] || source[:requirements] || source[:requirement]).map(&:to_s).uniq
        linked = snapshot.fetch(:requirements).select { |row| requirement_keys.include?(row[:key].to_s) }
        raise KeyError if linked.empty? || linked.length != requirement_keys.length
        subgroup = Integer(placement.fetch("subgroup").to_s, 10)
        allowed_subgroups = linked.map { |row| Array(row[:subgroups]).map(&:to_i) }
          .reduce { |shared, values| shared & values } || []
        raise KeyError unless allowed_subgroups.include?(subgroup)

        slot_id = Integer(placement.fetch("slot"), 10)
        raise KeyError unless snapshot.fetch(:time_slots).any? { |row| row[:key].to_i == slot_id }
        room_id = placement["room"].nil? ? nil : Integer(placement["room"], 10)
        raise KeyError if room_id && !snapshot.fetch(:rooms).any? { |row| row[:key].to_i == room_id }

        event_repo.load_one_for_update(event_id) || raise(KeyError)
        event_transfers.create_for_occurrence(event_id:, attributes: {
          original_date: source_date, transfer_type: "moved", new_date: target_date,
          new_time_slot_id: slot_id, new_room_id: room_id, new_subgroup_number: subgroup, created_by_id: actor_id,
          reason: "Изменение из опубликованного генератором расписания"
        })
        Array(placement["requirements"]).map(&:to_i).uniq.each do |requirement_id|
          semester_id = notify.semester_id_for(requirement_id)
          notify.enqueue_for(load_requirement_id: requirement_id, semester_id:, change: :transferred) if semester_id
        end
        1
      end

      # Apply a reviewed recurring-placement edit in place. The source snapshot was
      # checked under the shared placement lock; related teachers, rooms, status,
      # event IDs and event_batch_id remain on their original records.
      def apply_existing_edit(snapshot, placement)
        event_ids = Array(placement["source_event_ids"]).map { |id| Integer(id, 10) }.uniq
        raise KeyError if event_ids.empty?

        source_rows = snapshot.fetch(:published_lessons).select do |row|
          row[:key].to_s.match?(/\A\d+\z/) && event_ids.include?(Integer(row[:key], 10))
        end
        raise KeyError unless source_rows.map { |row| row[:key].to_i }.sort == event_ids.sort
        raise KeyError if source_rows.any? { |row| row[:dated] }

        batch_ids = source_rows.map { |row| row[:event_batch_id].to_s }.uniq
        raise KeyError unless batch_ids.one?
        expected_batch = batch_ids.first
        if expected_batch.empty?
          raise KeyError unless source_rows.one?
        else
          current_batch_ids = event_repo.batch_events(event_ids.first).map { |row| row[:id].to_i }.sort
          raise KeyError unless current_batch_ids == event_ids.sort
        end

        day = DAYS[placement.fetch("weekday").to_s]
        slot_id = Integer(placement.fetch("slot"), 10)
        slot_exists = snapshot.fetch(:time_slots).any? { |row| row[:key].to_i == slot_id }
        raise KeyError unless day && slot_exists
        week = snapshot.fetch(:week_types).find { |row| row[:code].to_s == placement.fetch("week_type").to_s }
        allowed_week_types = source_rows.first[:week_type].to_s == "both" ? ["both"] : %w[even odd]
        raise KeyError unless week && allowed_week_types.include?(week[:code].to_s)
        room_value = placement["room"]
        room_id = room_value.nil? || room_value.to_s.empty? ? nil : Integer(room_value, 10)
        unless room_id.nil? || snapshot.fetch(:rooms).any? { |row| row[:key].to_i == room_id }
          raise KeyError
        end
        subgroup = Integer(placement.fetch("subgroup").to_s, 10)
        linked_requirements = Array(placement["requirements"]).map(&:to_s).uniq
          .map { |key| snapshot.fetch(:requirements).find { |row| row[:key].to_s == key } }
        raise KeyError if linked_requirements.empty? || linked_requirements.any?(&:nil?)
        allowed_subgroups = linked_requirements.map { |row| Array(row[:subgroups]).map(&:to_i) }
          .reduce { |shared, values| shared & values } || []
        raise KeyError unless allowed_subgroups.include?(subgroup)

        # Final deterministic analysis has already checked the complete selected
        # timetable for room capacity, assignments, reservations and clashes.
        event_ids.each do |event_id|
          event_repo.load_one_for_update(event_id) || raise(KeyError)
          event_repo.update(event_id, { day_of_week: day, time_slot_id: slot_id, room_id:,
                                        week_type_id: Integer(week.fetch(:key), 10), subgroup_number: subgroup })
        end
        source_rows.map { |row| row[:requirement].to_i }.uniq.each do |requirement_id|
          semester_id = notify.semester_id_for(requirement_id)
          notify.enqueue_for(load_requirement_id: requirement_id, semester_id:, change: :updated) if semester_id
        end
        event_ids.length
      end

      def json_array(value)
        value = JSON.parse(value) if value.is_a?(String)
        value.is_a?(Array) ? value : []
      end

      def unresolved_errors?(value)
        json_array(value).any? do |finding|
          finding.is_a?(Hash) && (finding["severity"] || finding[:severity]).to_s == "error"
        end
      end

      def progress_count(value)
        progress = value.is_a?(String) ? JSON.parse(value) : value
        progress.is_a?(Hash) ? progress.fetch("published_count", 0).to_i : 0
      end

      # Publishing changes the remaining-hours snapshot, which can renumber a
      # requirement's lesson units. Keep each still-private proposal row tied to
      # a valid unit with the same subgroup and supported week type before the
      # new snapshot becomes the run's authoritative source.
      def rebase_lesson_units(proposal, snapshot)
        requirements = snapshot.fetch(:requirements).to_h { |row| [row[:key].to_s, row] }
        used_ordinals = Hash.new { |hash, key| hash[key] = [] }

        proposal.map do |placement|
          next placement if existing_edit?(placement) || dated_edit?(placement)

          requirement_keys = Array(placement["requirements"])
          requirement_keys = [placement.fetch("requirement")] if requirement_keys.empty?
          requirement_keys = requirement_keys.map(&:to_s).uniq
          linked = requirement_keys.map { |key| requirements[key] }
          primary_key = placement.fetch("requirement").to_s
          primary = requirements[primary_key]
          raise KeyError unless primary && linked.none?(&:nil?) && linked.include?(primary)

          unit_lists = linked.map { |row| Array(row[:lesson_units]) }
          signatures = unit_lists.map do |units|
            units.map do |unit|
              [unit[:ordinal].to_i, unit[:subgroup].to_i, Array(unit[:week_types]).map(&:to_s)]
            end
          end.uniq
          raise KeyError unless signatures.one?

          subgroup = placement.fetch("subgroup", 0).to_i
          week_type = placement.fetch("week_type").to_s
          candidates = Array(primary[:lesson_units]).select do |unit|
            unit[:subgroup].to_i == subgroup && Array(unit[:week_types]).map(&:to_s).include?(week_type)
          end
          candidate = candidates.find do |unit|
            requirement_keys.none? { |key| used_ordinals[key].include?(unit[:ordinal].to_i) }
          end
          raise KeyError unless candidate

          requirement_keys.each { |key| used_ordinals[key] << candidate[:ordinal].to_i }
          placement.merge("lesson_unit_ordinal" => candidate[:ordinal].to_i)
        end
      end
    end
  end
end
