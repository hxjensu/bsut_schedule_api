# frozen_string_literal: true

require "dry/inflector"
require "json"

module Admin
  module Authorization
    # Resolves the owning faculty/kafedra(s) of a resource, following the ownership chains of
    # the distributed schema. Used only for write authorization (never the read hot path),
    # so a few small lookups per call is acceptable.
    #
    # For an existing row (update/destroy) the resource's own row is loaded and climbed via
    # its foreign keys; for a create, the same foreign keys are read from the request body —
    # so both paths share one `compute_owners` switch.
    class ScopeResolver
      include Deps[
        "relations.kafedras",
        "relations.faculties",
        "relations.specialities",
        "relations.student_groups",
        "relations.student_group_semesters",
        "relations.student_group_semester_periods",
        "relations.teachers",
        "relations.teacher_on_kafedras",
        "relations.curriculum_streams",
        "relations.study_load_requirements",
        "relations.teaching_assignments",
        "relations.assignment_room_references",
        "relations.schedule_events",
        "relations.event_teachers",
        "relations.teacher_time_constraints",
        "relations.room_reservations",
        "relations.weekday_transfers",
        "relations.event_transfers",
        "relations.schedule_generation_runs"
      ]

      INFLECTOR = Dry::Inflector.new

      def owners_for(resource, id)
        relation = relation_for(resource)
        return [] unless relation

        row = fetch_one(relation, id)
        row ? compute_owners(resource, row) : []
      end

      def requested_generation_run_by?(run_id, account_id)
        return false unless /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i.match?(run_id.to_s)

        run = fetch_one(schedule_generation_runs, run_id)
        run && run[:requested_by_account_id].to_s == account_id.to_s
      end

      def generation_run_owner_groups(run_id)
        run = fetch_one(schedule_generation_runs, run_id)
        return [] unless run

        generation_scope_owner_groups(run)
      end

      # The run owner may prepare a proposal, while a separately authorized publisher
      # may approve only the selected rows that fall inside the publisher's grant.
      def publication_owner_groups(params)
        data = symbolize(params)
        run_id = data[:id]
        run = fetch_one(schedule_generation_runs, run_id)
        return [] unless run && run[:status].to_s == "proposed"

        proposal = run[:proposal]
        proposal = JSON.parse(proposal) if proposal.is_a?(String)
        return [] unless proposal.is_a?(Array)

        accepted = Array(data.dig(:generation_run, :accepted_keys)).map(&:to_s)
        rows = accepted.empty? ? proposal : proposal.select { |row| accepted.include?(row["key"].to_s) }
        return [] if rows.empty? || (!accepted.empty? && rows.length != accepted.uniq.length)

        rows.map do |row|
          case row["action"].to_s
          when "update_existing"
            Array(row["source_event_ids"]).flat_map { |event_id| owners_for_schedule_event(event_id) }
          when "move_dated_occurrence"
            Array(row["source_schedule_event_ids"]).flat_map { |event_id| owners_for_schedule_event(event_id) }
          else
            requirement_ids = Array(row["requirements"])
            requirement_ids = [row["requirement"]] if requirement_ids.empty?
            requirement_ids.flat_map { |requirement_id| owners_for_load_requirement(requirement_id) }
          end
        end
      rescue JSON::ParserError, TypeError
        []
      end

      # Resources created under a parent route (`.../parent/:id/children`) whose contract
      # body has no field for the parent FK — the route's `:id` segment *is* that FK.
      NESTED_PARENT_KEY = {
        "event_transfers"                => :schedule_event_id,
        "student_group_semester_periods" => :student_group_semester_id,
        # add_semester/generate_semesters are POST .../student_groups/:id/semesters —
        # the parent student_group's id, not a field in the submitted body.
        "student_group_semesters"        => :group_id
      }.freeze

      def owners_from_params(resource, params)
        return owners_for_notice_export(params) if resource.to_s == "notice_exports"

        data = unwrap(resource, params)
        parent_key = NESTED_PARENT_KEY[resource.to_s]
        data = data.merge(parent_key => symbolize(params)[:id]) if parent_key

        compute_owners(resource, data)
      end

      # Owners implied by the *target* of a reassignable FK, present only if the request
      # body actually touches that field — returns nil (not an empty array) when the body
      # doesn't attempt a reassignment, so callers can tell "no reassignment" apart from
      # "reassigning to nothing owns this."
      def reassignment_owners(resource, params)
        data = unwrap(resource, params)

        case resource.to_s
        when "kafedras"
          return nil unless data.key?(:faculty_id)

          [Owner.new(faculty_id: data[:faculty_id], kafedra_id: nil)]
        when "teacher_on_kafedras", "curriculum_streams"
          return nil unless data.key?(:kafedra_id)

          [kafedra_owner(data[:kafedra_id])].compact
        when "study_load_requirements"
          return nil unless data.key?(:stream_id)

          owners_for_stream(data[:stream_id])
        when "teaching_assignments"
          reassigned_teaching_assignment_owners(data)
        end
      end

      # Owner *groups* for payloads that reference several independently-owned records at
      # once (`schedule_events#from_recommendation`'s `load_requirement_ids`, each of which
      # may belong to a different kafedra). Unlike every other lookup here, a single flat
      # Owner list with ANY-of semantics is wrong for this shape — accepting a recommendation
      # spanning several kafedras must require scope over *all* of them, not just one. Returns
      # nil when the resource/payload doesn't have this shape, so callers can fall back to the
      # normal single-group resolution; otherwise one owner list per referenced id.
      def multi_owner_groups(resource, params, action: nil)
        case resource.to_s
        when "schedule_generation_runs" then generation_scope_owner_groups(params) if action == :create
        when "teachers" then teacher_assignment_owner_groups(params) if action == :create
        when "schedule_events" then recommendation_owner_groups(params)
        when "event_transfers" then transfer_owner_groups(params) if action == :create
        end
      end

      private

      def teacher_assignment_owner_groups(params)
        assignments = Array(symbolize(params)[:kafedra_assignments])
        return [[]] if assignments.empty?

        assignments.map do |assignment|
          kafedra_id = symbolize(assignment)[:kafedra_id]
          [kafedra_owner(kafedra_id)].compact
        end
      end

      def swap_owner_groups(params)
        data = symbolize(params)
        return nil unless data.key?(:swap)
        return [[]] unless data[:swap].is_a?(Hash)

        swap = symbolize(data[:swap])
        [data[:id], swap[:target_event_id]].map do |id|
          value = id.to_s
          next [] unless /\A[0-9]+\z/.match?(value)

          number = Integer(value, 10, exception: false)
          number&.positive? ? owners_for_schedule_event(number) : []
        end
      end

      def transfer_owner_groups(params)
        data = symbolize(params)
        return swap_owner_groups(params) if data.key?(:swap)
        return nil unless data.key?(:batch)
        return [[]] unless data[:batch].is_a?(Hash)

        moves = Array(symbolize(data[:batch])[:moves])
        return [[]] if moves.empty?

        moves.map do |move|
          id = symbolize(move)[:event_id].to_s
          next [] unless /\A[0-9]+\z/.match?(id)

          number = Integer(id, 10, exception: false)
          number&.positive? ? owners_for_schedule_event(number) : []
        end
      end

      def recommendation_owner_groups(params)
        ids = Array(symbolize(params).dig(:recommendation, :load_requirement_ids)).compact.uniq
        return nil if ids.empty?

        ids.map { |id| owners_for_load_requirement(id) }
      end

      def reassigned_teaching_assignment_owners(data)
        return nil unless data.key?(:load_requirement_id)

        owners_for_load_requirement(data[:load_requirement_id])
      end

      def compute_owners(resource, data)
        data = symbolize(data)

        case resource
        when "kafedras"
          [Owner.new(faculty_id: data[:faculty_id], kafedra_id: data[:id])]
        when "specialities"
          [Owner.new(faculty_id: data[:faculty_id], kafedra_id: nil)]
        when "student_groups"
          [faculty_owner_for_speciality(data[:speciality_id])]
        when "student_group_semesters"
          [faculty_owner_for_group(data[:group_id])]
        when "student_group_semester_periods"
          owners_for_group_semester(data[:student_group_semester_id])
        when "teachers"
          owners_for_teacher(data[:id])
        when "teacher_on_kafedras"
          [kafedra_owner(data[:kafedra_id])]
        when "event_teachers"
          owners_for_teacher_on_kafedra(data[:teacher_on_kafedra_id])
        when "event_rooms"
          owners_for_schedule_event(data[:schedule_event_id])
        when "teacher_time_constraints"
          owners_for_teacher(data[:teacher_id])
        when "curriculum_streams"
          [kafedra_owner(data[:kafedra_id])]
        when "study_load_requirements"
          owners_for_stream(data[:stream_id])
        when "teaching_assignments"
          owners_for_load_requirement(data[:load_requirement_id])
        when "assignment_room_references"
          owners_for_teaching_assignment(data[:teaching_assignment_id])
        when "schedule_events"
          owners_for_load_requirement(data[:load_requirement_id])
        when "teacher_schedule_wishes"
          owners_for_load_requirement(data[:load_requirement_id])
        when "schedule_recommendations"
          owners_for_recommendation_group(data[:student_group_semester_id])
        when "schedule_generation_runs"
          data[:scope_type].to_s == "faculty" ? [Owner.new(faculty_id: data[:faculty_id], kafedra_id: nil)] : []
        when "room_reservations"
          owners_for_teacher(data[:teacher_id])
        when "weekday_transfers"
          data[:student_group_id] ? [faculty_owner_for_group(data[:student_group_id])] : []
        when "event_transfers"
          owners_for_schedule_event(data[:schedule_event_id])
        else
          []
        end.compact
      end

      # --- ownership-chain helpers -------------------------------------------------------

      def kafedra_owner(kafedra_id)
        return nil if kafedra_id.nil?

        kafedra = fetch_one(kafedras, kafedra_id)
        Owner.new(faculty_id: kafedra && kafedra[:faculty_id], kafedra_id: kafedra_id)
      end

      def teacher_on_kafedra_kafedra(tok_id)
        tok = fetch_one(teacher_on_kafedras, tok_id)
        tok && tok[:kafedra_id]
      end

      def faculty_owner_for_speciality(speciality_id)
        return nil if speciality_id.nil?

        speciality = fetch_one(specialities, speciality_id)
        Owner.new(faculty_id: speciality && speciality[:faculty_id], kafedra_id: nil)
      end

      def owners_for_teacher(teacher_id)
        return [] if teacher_id.nil?

        teacher_on_kafedras.where(teacher_id: teacher_id).to_a
                           .map { |link| kafedra_owner(symbolize(link)[:kafedra_id]) }
                           .compact
      end

      def owners_for_stream(stream_id)
        return [] if stream_id.nil?

        stream = fetch_one(curriculum_streams, stream_id)
        [kafedra_owner(stream && stream[:kafedra_id])].compact
      end

      def owners_for_teacher_on_kafedra(tok_id)
        return [] if tok_id.nil?

        [kafedra_owner(teacher_on_kafedra_kafedra(tok_id))].compact
      end

      def owners_for_teaching_assignment(assignment_id)
        return [] if assignment_id.nil?

        assignment = fetch_one(teaching_assignments, assignment_id)
        owners_for_load_requirement(assignment && assignment[:load_requirement_id])
      end

      def owners_for_load_requirement(load_requirement_id)
        return [] if load_requirement_id.nil?

        requirement = fetch_one(study_load_requirements, load_requirement_id)
        owners_for_stream(requirement && requirement[:stream_id])
      end

      # A recommendation request identifies its target group-semester, not one load
      # requirement. Resolve every curriculum stream in that group so a scoped
      # faculty/kafedra administrator is authorized against the same ownership boundary
      # as the recommendation engine. The normal owner check uses ANY semantics here:
      # recommendations are a read-like preview, while the subsequent
      # schedule_events#from_recommendation write re-checks every requirement carried by
      # the signed placement payload.
      def owners_for_recommendation_group(group_semester_id)
        return [] if group_semester_id.nil?

        owners = curriculum_streams.where(group_semester_id: group_semester_id).to_a
                                   .filter_map { |stream| kafedra_owner(symbolize(stream)[:kafedra_id]) }
        owners.any? ? owners : owners_for_group_semester(group_semester_id)
      end

      def owners_for_schedule_event(schedule_event_id)
        return [] if schedule_event_id.nil?

        event = fetch_one(schedule_events, schedule_event_id)
        owners_for_load_requirement(event && event[:load_requirement_id])
      end

      # Notice export creation has no row yet. Its source is identified by a
      # teacher_id or kafedra_id route parameter, never by an untrusted object key.
      def owners_for_notice_export(params)
        data = symbolize(params)
        if data[:kafedra_id]
          [kafedra_owner(data[:kafedra_id])].compact
        elsif data[:teacher_id]
          owners_for_teacher(data[:teacher_id])
        else
          []
        end
      end

      def generation_scope_owner_groups(params)
        data = unwrap("schedule_generation_runs", params)
        return [[Owner.new(faculty_id: data[:faculty_id], kafedra_id: nil)]] if data[:scope_type].to_s == "faculty"
        return nil unless data[:scope_type].to_s == "university"

        faculties.to_a.map { |faculty| [Owner.new(faculty_id: value(faculty, :id), kafedra_id: nil)] }
      end

      def value(row, key)
        row.respond_to?(key) ? row.public_send(key) : symbolize(row)[key]
      end

      def faculty_owner_for_group(group_id)
        return nil if group_id.nil?

        sg = fetch_one(student_groups, group_id)
        faculty_owner_for_speciality(sg && sg[:speciality_id])
      end

      def owners_for_group_semester(group_semester_id)
        return [] if group_semester_id.nil?

        gs = fetch_one(student_group_semesters, group_semester_id)
        [faculty_owner_for_group(gs && gs[:group_id])].compact
      end

      # --- plumbing ----------------------------------------------------------------------

      def relation_for(resource)
        respond_to?(resource, true) ? send(resource) : nil
      end

      def fetch_one(relation, id)
        return nil if id.nil?

        row = relation.where(id: id).one
        row && symbolize(row)
      end

      def unwrap(resource, params)
        params = symbolize(params)
        singular = INFLECTOR.singularize(resource).to_sym
        nested = params[singular]
        nested.respond_to?(:to_h) && !nested.nil? ? symbolize(nested) : params
      end

      def symbolize(row)
        return {} if row.nil?

        hash = row.respond_to?(:to_h) ? row.to_h : row
        hash.each_with_object({}) { |(key, value), acc| acc[key.to_sym] = value }
      end
    end
  end
end
