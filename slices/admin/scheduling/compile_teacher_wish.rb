# frozen_string_literal: true

require "json"
require "net/http"
require "securerandom"
require "uri"

module Admin
  module Scheduling
    class CompileTeacherWish
      class Failure < StandardError
        attr_reader :code

        def initialize(code)
          @code = code
          super(code)
        end
      end

      VERSION = "russian-templates-v32"
      WEEKDAYS = %w[monday tuesday wednesday thursday friday saturday].freeze
      WEEK_TYPES = %w[both even odd].freeze
      FINDING_CODES = %w[
        AMBIGUOUS_PREFERENCE PROFILE_TEXT_CONTRADICTION UNSUPPORTED_PREFERENCE
        UNSUPPORTED_ROOM_CAPABILITY
      ].freeze

      include Deps[
        context: "scheduling.build_teacher_preference_context",
        wishes: "repos.teacher_schedule_wish_repo"
      ]

      def call(teacher_id:, semester_id:, text:, wish_id: SecureRandom.uuid, requirement_id: nil)
        source = text.to_s.strip
        raise Failure, "EMPTY_WISH" if source.empty?
        raise Failure, "WISH_TOO_LONG" if source.length > 2000

        preference_context = context.call(teacher_id:, semester_id:)
        context_fingerprint = context.fingerprint(preference_context, requirement_id:)
        data = preference_context.merge(
          teacher_wishes: [{ key: wish_id, teacher: teacher_id.to_s, text: source,
                             requirement: requirement_id&.to_s }]
        )
        result = request_compiler(data)
        proposals = result["proposals"]
        findings = result["findings"]
        unless result.keys.sort == %w[findings proposals] &&
               proposals.is_a?(Array) && proposals.all? { |proposal| proposal.is_a?(Hash) } &&
               findings.is_a?(Array) && findings.all? { |finding| finding.is_a?(Hash) }
          raise Failure, "SCHEDULER_INVALID_RESPONSE"
        end
        unless valid_compilation?(proposals, findings, teacher_id:, wish_id:, requirement_id:, requirements: data[:requirements],
                                  available_slots: data[:available_slots])
          raise Failure, "SCHEDULER_INVALID_RESPONSE"
        end

        proposals = add_requirement_labels(proposals, data[:requirements])
        conflicts = wishes.contradictory_preferences(
          teacher_id:, semester_id:, proposals:, except_id: wish_id
        )
        unless conflicts[:proposal_indexes].empty?
          proposals = proposals.each_with_index.filter_map do |proposal, index|
            proposal unless conflicts[:proposal_indexes].include?(index)
          end
          findings << {
            "code" => "CONTRADICTORY_TEACHER_WISH",
            "severity" => "review",
            "sources" => ([wish_id.to_s] + conflicts[:wish_ids]).uniq,
            "message" => "Это пожелание противоречит другому активному пожеланию преподавателя. Уточните, какое правило оставить; новое пожелание не будет учтено автоматически."
          }
        end

        { id: wish_id, proposals:, findings:, compiler_version: VERSION, context_fingerprint: }
      end

      private

      def add_requirement_labels(proposals, requirements)
        requirements_by_key = Array(requirements).to_h { |row| [value(row, :key).to_s, row] }
        proposals.map do |proposal|
          requirement_key = proposal.dig("scope", "requirement")
          requirement = requirements_by_key[requirement_key.to_s] if requirement_key
          next proposal unless requirement

          label = %i[subject activity].filter_map { |key| value(requirement, key).to_s.strip }
            .reject(&:empty?).join(" · ")
          label.empty? ? proposal : proposal.merge("display_label" => label)
        end
      end

      def value(row, key)
        row[key] || row[key.to_s]
      end

      def valid_compilation?(proposals, findings, teacher_id:, wish_id:, requirement_id:, requirements:, available_slots:)
        return false if proposals.length > WEEKDAYS.length || findings.length > 1
        return false if proposals.empty? == findings.empty?

        proposals.all? do |proposal|
          valid_proposal?(proposal, teacher_id:, wish_id:, requirement_id:, requirements:, available_slots:)
        end && findings.all? { |finding| valid_finding?(finding, wish_id:) }
      end

      def valid_proposal?(proposal, teacher_id:, wish_id:, requirement_id:, requirements:, available_slots:)
        type = proposal["type"]
        required = %w[schema_version type scope strength status source]
        fields = case type
        when "available_slot", "unavailable_slot"
          required + %w[weekday slots week_type]
        when "consecutive_lessons"
          required + %w[pair_count]
        else
          return false
        end
        return false unless proposal.keys.sort == fields.sort
        return false unless proposal["schema_version"] == 1 && proposal["strength"] == "soft" &&
                            proposal["status"] == "proposed" && proposal["source"] == wish_id.to_s

        scope = proposal["scope"]
        return false unless scope.is_a?(Hash) && scope["teacher"] == teacher_id.to_s
        return false unless scope_requirement_valid?(scope, teacher_id:, requirement_id:, requirements:)

        if type == "consecutive_lessons"
          return false unless [ ["teacher"], %w[requirement teacher] ].include?(scope.keys.sort) &&
                              proposal["pair_count"] == 1

          unless scope.key?("requirement")
            teacher_has_load = Array(requirements).any? do |row|
              Array(value(row, :teachers) || [value(row, :teacher)]).map(&:to_s).include?(teacher_id.to_s)
            end
            return teacher_has_load
          end

          true
        else
          return false unless [["teacher"], %w[requirement teacher]].include?(scope.keys.sort)
          WEEKDAYS.include?(proposal["weekday"]) &&
            WEEK_TYPES.include?(proposal["week_type"]) && proposal["slots"].is_a?(Array) &&
            !proposal["slots"].empty? && proposal["slots"].uniq == proposal["slots"] &&
            proposal["slots"].all? do |slot|
              slot.is_a?(String) && slot.match?(/\Ap[1-9]\z/) && Array(available_slots).include?(slot)
            end
        end
      end

      def scope_requirement_valid?(scope, teacher_id:, requirement_id:, requirements:)
        return false if requirement_id && scope["requirement"].to_s != requirement_id.to_s
        return true unless scope.key?("requirement")

        requirement = Array(requirements).find { |row| value(row, :key).to_s == scope["requirement"].to_s }
        requirement && Array(value(requirement, :teachers)).map(&:to_s).include?(teacher_id.to_s)
      end

      def valid_finding?(finding, wish_id:)
        finding.keys.sort == %w[code message severity sources] &&
          FINDING_CODES.include?(finding["code"]) && finding["severity"] == "review" &&
          finding["sources"] == [wish_id.to_s] && finding["message"].is_a?(String) &&
          !finding["message"].strip.empty?
      end

      def request_compiler(data)
        base = URI((ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.scheduler_url : ENV.fetch("SCHEDULER_URL", "http://scheduler:8100")))
        uri = base + "/v1/compile-preferences"
        request = Net::HTTP::Post.new(uri)
        request["Content-Type"] = "application/json"
        request.body = JSON.generate(data)
        response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                   open_timeout: 5, read_timeout: 20, write_timeout: 10) do |http|
          http.request(request)
        end
        raise Failure, "SCHEDULER_UNAVAILABLE" unless response.code.to_i == 200

        document = JSON.parse(response.body)
        raise Failure, "SCHEDULER_INVALID_RESPONSE" unless document.is_a?(Hash)

        document
      rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, SocketError, IOError
        raise Failure, "SCHEDULER_UNAVAILABLE"
      rescue JSON::ParserError, TypeError
        raise Failure, "SCHEDULER_INVALID_RESPONSE"
      end
    end
  end
end
