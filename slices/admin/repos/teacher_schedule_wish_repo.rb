# frozen_string_literal: true

require "json"

module Admin
  module Repos
    class TeacherScheduleWishRepo < Admin::DB::Repo
      commands :create

      PREFERENCE_CONTEXT_LOCK_NAMESPACE = 1_835_625_582

      def create_submission(id:, teacher_id:, semester_id:, account_id:, source_text:, compiled_proposals:, findings:, compiler_version:, context_fingerprint:, load_requirement_id: nil)
        create(
          id:,
          teacher_id: teacher_id.to_i, semester_id: semester_id.to_i,
          load_requirement_id: load_requirement_id&.to_i,
          submitted_by_account_id: account_id, source_text: source_text.strip,
          compiled_proposals: Sequel.lit("?::jsonb", JSON.generate(compiled_proposals)),
          findings: Sequel.lit("?::jsonb", JSON.generate(findings)), compiler_version:, context_fingerprint:,
          status: findings.empty? ? "submitted" : "review", revision: 0,
          submitted_at: Time.now, created_at: Time.now, updated_at: Time.now
        )
      end

      def for_teacher(teacher_id:, semester_id:)
        teacher_schedule_wishes.where(teacher_id: teacher_id.to_i, semester_id: semester_id.to_i)
          .order(Sequel.desc(:submitted_at)).to_a
      end

      def for_semester(semester_id:)
        teacher_schedule_wishes.where(semester_id: semester_id.to_i)
          .order(Sequel.desc(:submitted_at)).to_a
      end

      def account_roles(account_ids:)
        ids = Array(account_ids).compact.uniq
        return {} if ids.empty?

        teacher_schedule_wishes.dataset.db[:accounts].where(id: ids).select(:id, :role).all
          .to_h { |row| [row[:id].to_s, row[:role].to_s] }
      end

      def requirement_labels(load_requirement_ids:)
        ids = Array(load_requirement_ids).compact.map(&:to_i).select(&:positive?).uniq
        return {} if ids.empty?

        rows = teacher_schedule_wishes.dataset.db[:study_load_requirements]
          .join(:curriculum_streams, { id: Sequel[:study_load_requirements][:stream_id] })
          .join(:subjects, { id: Sequel[:curriculum_streams][:subject_id] })
          .join(:activity_types, { id: Sequel[:study_load_requirements][:activity_type_id] })
          .where(Sequel[:study_load_requirements][:id] => ids)
          .select(Sequel[:study_load_requirements][:id].as(:requirement_id),
                  Sequel[:subjects][:name].as(:subject), Sequel[:activity_types][:name].as(:activity)).all
        rows.to_h do |row|
          label = [row[:subject], row[:activity]].compact.map(&:to_s).reject(&:empty?).join(" · ")
          [row[:requirement_id].to_i, label]
        end
      end

      def requirement_labels_with_groups(load_requirement_ids:)
        ids = Array(load_requirement_ids).compact.map(&:to_i).select(&:positive?).uniq
        return {} if ids.empty?

        rows = teacher_schedule_wishes.dataset.db[:study_load_requirements]
          .join(:curriculum_streams, id: Sequel[:study_load_requirements][:stream_id])
          .join(:subjects, id: Sequel[:curriculum_streams][:subject_id])
          .join(:activity_types, id: Sequel[:study_load_requirements][:activity_type_id])
          .join(:student_group_semesters, id: Sequel[:curriculum_streams][:group_semester_id])
          .join(:student_groups, id: Sequel[:student_group_semesters][:group_id])
          .join(:specialities, id: Sequel[:student_groups][:speciality_id])
          .join(:semesters, id: Sequel[:student_group_semesters][:semester_id])
          .where(Sequel[:study_load_requirements][:id] => ids)
          .select(Sequel[:study_load_requirements][:id].as(:requirement_id), Sequel[:subjects][:name].as(:subject),
                  Sequel[:activity_types][:name].as(:activity), Sequel[:specialities][:name].as(:speciality),
                  Sequel[:student_groups][:year_of_admission], Sequel[:student_groups][:funding_basis],
                  Sequel[:semesters][:start_year]).all
        rows.to_h do |row|
          course = row[:year_of_admission] && row[:start_year].to_i - row[:year_of_admission].year + 1
          group = "#{row[:speciality]}-#{course}#{row[:funding_basis] == 'paid' ? 2 : 1}" if course&.positive?
          [row[:requirement_id].to_i, [row[:subject], row[:activity], group].compact.map(&:to_s).reject(&:empty?).join(" · ")]
        end
      end

      def fetch(id)
        teacher_schedule_wishes.by_pk(id).one
      end

      def with_preference_context_lock
        transaction do
          # Use the same global lock order as generation snapshots and source
          # writes: placement context first, then teacher preference context.
          teacher_schedule_wishes.dataset.db.get(
            Sequel.function(:pg_advisory_xact_lock, 1_835_625_579, 1)
          )
          teacher_schedule_wishes.dataset.db.get(
            Sequel.function(:pg_advisory_xact_lock, PREFERENCE_CONTEXT_LOCK_NAMESPACE, 1)
          )
          yield
        end
      end

      def contradictory_preferences(teacher_id:, semester_id:, proposals:, except_id:)
        incoming = json_array(proposals)
        return { proposal_indexes: [], wish_ids: [] } if incoming.empty?

        active = for_teacher(teacher_id:, semester_id:).reject do |wish|
          value(wish, :id).to_s == except_id.to_s || !%w[submitted review approved].include?(value(wish, :status).to_s)
        end
        compiled = active.map do |wish|
          [wish, json_array(value(wish, :compiled_proposals)).map { |row| stringify_keys(row) }]
        end
        proposal_indexes = incoming.each_index.select do |index|
          compiled.any? do |_wish, rules|
            rules.any? { |existing| contradictory_rules?(incoming[index], existing) }
          end
        end
        wish_ids = compiled.filter_map do |wish, rules|
          value(wish, :id).to_s if incoming.any? { |proposal| rules.any? { |existing| contradictory_rules?(proposal, existing) } }
        end
        { proposal_indexes:, wish_ids: }
      end

      def review(id:, decision:, account_id:, expected_revision:)
        return false unless %w[approved rejected].include?(decision.to_s)

        source_statuses = decision.to_s == "rejected" ? %w[submitted review approved] : %w[submitted review]
        teacher_schedule_wishes.where(id:, status: source_statuses, revision: expected_revision.to_i).update(
          status: decision.to_s, reviewed_by_account_id: account_id, reviewed_at: Time.now,
          revision: Sequel[:revision] + 1, updated_at: Time.now
        ).positive?
      end

      def refresh_compilation(id:, compiled_proposals:, findings:, compiler_version:, context_fingerprint:, expected_revision:)
        teacher_schedule_wishes.where(id:, status: %w[submitted review], revision: expected_revision.to_i).update(
          compiled_proposals: Sequel.lit("?::jsonb", JSON.generate(compiled_proposals)),
          findings: Sequel.lit("?::jsonb", JSON.generate(findings)), compiler_version:,
          context_fingerprint:,
          status: "review", revision: Sequel[:revision] + 1, updated_at: Time.now
        ).positive?
      end

      def invalidate_approved_context(id:, expected_fingerprint:, expected_compiler_version: nil, findings:)
        conditions = { id:, status: "approved", context_fingerprint: expected_fingerprint }
        conditions[:compiler_version] = expected_compiler_version unless expected_compiler_version.nil?
        teacher_schedule_wishes.where(conditions).update(
          status: "review", reviewed_by_account_id: nil, reviewed_at: nil,
          findings: Sequel.lit("?::jsonb", JSON.generate(findings)),
          revision: Sequel[:revision] + 1, updated_at: Time.now
        ).positive? ? fetch(id) : nil
      end

      private

      def contradictory_rules?(left, right)
        opposite = { "available_slot" => "unavailable_slot", "unavailable_slot" => "available_slot" }
        return false unless opposite[left["type"]] == right["type"]
        left_scope = left["scope"] || {}
        right_scope = right["scope"] || {}
        return false if left_scope["teacher"] && right_scope["teacher"] && left_scope["teacher"].to_s != right_scope["teacher"].to_s
        return false if left_scope["requirement"] && right_scope["requirement"] &&
                        left_scope["requirement"].to_s != right_scope["requirement"].to_s
        return false unless left["weekday"] == right["weekday"]
        return false if (Array(left["slots"]).map(&:to_s) & Array(right["slots"]).map(&:to_s)).empty?

        left_week = left["week_type"].to_s
        right_week = right["week_type"].to_s
        left_week = "both" if left_week.empty?
        right_week = "both" if right_week.empty?
        left_week == right_week || left_week == "both" || right_week == "both"
      end

      def json_array(value)
        parsed = value.is_a?(String) ? JSON.parse(value) : value
        parsed.is_a?(Array) ? parsed : []
      rescue JSON::ParserError, TypeError
        []
      end

      def stringify_keys(value)
        return value unless value.is_a?(Hash)

        value.to_h { |key, child| [key.to_s, child] }
      end

      def value(row, key)
        row.respond_to?(key) ? row.public_send(key) : row&.[](key)
      end
    end
  end
end
