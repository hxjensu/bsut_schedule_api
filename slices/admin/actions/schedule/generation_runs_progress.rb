# frozen_string_literal: true

require "digest"

module Admin
  module Actions
    module Schedule
      # Internal capability endpoint used only by the isolated solver worker.
      # The per-run callback token is never included in administrator run responses.
      class GenerationRunsProgress < APIGeteway::Action
        include Deps[repo: "repos.schedule_generation_run_repo"]

        RUN_ID = /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i
        PROGRESS_TOKEN = /\A[0-9a-f]{64}\z/
        INTEGER_FIELDS = %w[placed total solutions branches conflicts bound_updates].freeze
        FLOAT_FIELDS = %w[elapsed_seconds best_objective objective_bound solver_idle_seconds].freeze
        PHASES = %w[preparing presolving searching validating complete].freeze

        def handle(request, response)
          id = request.params[:id].to_s
          progress_token = request.env["HTTP_X_SCHEDULE_GENERATION_PROGRESS_TOKEN"].to_s
          unless RUN_ID.match?(id) && PROGRESS_TOKEN.match?(progress_token)
            response.status = 404
            return
          end

          metrics = normalize_metrics(request.params[:progress])
          unless metrics && (!metrics.key?("placed") || metrics["placed"] <= metrics["total"]) &&
                 repo.record_solver_progress(id, progress_token_digest: Digest::SHA256.hexdigest(progress_token), metrics:)
            response.status = 404
            return
          end

          response.status = 204
          response.body = []
        rescue ArgumentError, TypeError, FloatDomainError
          response.status = 422
          response.body = { error: "invalid progress" }.to_json
        end

        private

        def normalize_metrics(value)
          return unless value.respond_to?(:to_h)

          source = value.to_h.transform_keys(&:to_s)
          return unless (source.keys - INTEGER_FIELDS - FLOAT_FIELDS - ["phase"]).empty?
          return unless source.key?("total")

          metrics = {}
          INTEGER_FIELDS.each do |key|
            next unless source.key?(key)

            number = Integer(source.fetch(key))
            return unless number.between?(0, 100_000_000)

            metrics[key] = number
          end
          FLOAT_FIELDS.each do |key|
            next unless source.key?(key)

            number = Float(source.fetch(key))
            return unless number.finite? && number.abs <= 1_000_000_000

            metrics[key] = number
          end
          if source.key?("phase")
            phase = source.fetch("phase").to_s
            return unless PHASES.include?(phase)

            metrics["phase"] = phase
          end
          metrics
        end
      end
    end
  end
end
