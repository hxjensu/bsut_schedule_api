# frozen_string_literal: true

require "json"
require "digest"
require "net/http"
require "securerandom"
require "uri"

module Admin
  module Scheduling
    class GenerateScheduleRun
      include Deps[
        repo: "repos.schedule_generation_run_repo",
        snapshot_builder: "scheduling.build_generation_snapshot"
      ]

      class SolverBusy < StandardError; end

      def call(run_id:, worker_id: nil)
        worker_id ||= "schedule-generation-#{Process.pid}-#{SecureRandom.hex(6)}"
        progress_token = SecureRandom.hex(32)
        token_digest = Digest::SHA256.hexdigest(progress_token)
        run = repo.claim(run_id, worker_id:, progress_token_digest: token_digest)
        return unless run

        result = with_lease_heartbeat(run.id, worker_id, token_digest) do
          return unless repo.checkpoint(run.id, worker_id:, phase: "preparing", placed: 0, total: 0)
          snapshot = snapshot_builder.call(
            scope_type: run.scope_type, faculty_id: run.faculty_id, semester_id: run.semester_id
          )
          source_digest = SnapshotDigest.call(snapshot)
          return unless repo.store_snapshot(id: run.id, worker_id:, snapshot:, source_digest:)

          run = repo.fetch(run.id)
          total = lesson_count(run.snapshot)
          repo.checkpoint(run.id, worker_id:, phase: "solving", placed: 0, total:)
          request_solver(run.snapshot, run_id: run.id, progress_token:)
        end
        repo.checkpoint(run.id, worker_id:, phase: "validating", placed: Array(result["placements"]).length,
                        total: Array(result["placements"]).length, details: result["solver_progress"] || {})
        if result["status"] == "infeasible" && result["reason"] && Array(result["findings"]).empty?
          result["findings"] = Array(result["findings"]) + [
            { "code" => result["reason"], "severity" => "error", "requirement" => result["requirement"] }
          ]
        end
        repo.complete(run.id, worker_id:, result:)
      rescue SolverBusy
        busy_retries = (run&.progress.is_a?(Hash) ? run.progress.fetch("busy_retries", 0).to_i : 0) + 1
        delay = solver_busy_retry_delay(busy_retries)
        Hanami.app["logger"].info("schedule solver busy; generation run requeued",
                                   run_id:, retry_after_seconds: delay, busy_retries:)
        repo.defer_solver_busy(run_id, worker_id:, retry_after_seconds: delay, busy_retries:) if run
      rescue BuildGenerationSnapshot::Unsupported => error
        repo.reject_preparation(run_id, worker_id:, error_code: error.code) if worker_id
      rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, SocketError, IOError => error
        Hanami.app["logger"].warn("schedule generation scheduler unavailable",
                                  run_id:, exception_class: error.class.name)
        repo.fail(run_id, worker_id:, error_code: "SCHEDULER_UNAVAILABLE") if worker_id
      rescue JSON::ParserError, KeyError, TypeError => error
        Hanami.app["logger"].warn("schedule generation returned an invalid response",
                                  run_id:, exception_class: error.class.name)
        repo.fail(run_id, worker_id:, error_code: "SCHEDULER_INVALID_RESPONSE") if worker_id
      rescue StandardError => error
        Hanami.app["logger"].error("schedule generation failed", exception_class: error.class.name,
                                    location: error.backtrace&.first)
        repo.fail(run_id, worker_id:, error_code: "SCHEDULE_GENERATION_FAILED") if worker_id
      end

      private

      def lesson_count(snapshot)
        Array(snapshot["requirements"]).sum do |requirement|
          units = requirement["lesson_units"]
          units.is_a?(Array) ? units.length : requirement["weekly_meetings"].to_i
        end
      end

      def request_solver(snapshot, run_id:, progress_token:)
        base = URI((ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.scheduler_url : ENV.fetch("SCHEDULER_URL", "http://scheduler:8100")))
        seconds = ENV["SCHEDULER_SOLVE_SECONDS"]
        seconds = Integer(seconds, 10) if seconds && !seconds.empty?
        raise ArgumentError, "SCHEDULER_SOLVE_SECONDS must be positive" if seconds && seconds < 1

        uri = base + "/v1/solve"
        request = Net::HTTP::Post.new(uri)
        request["Content-Type"] = "application/json"
        request["X-Solve-Seconds"] = seconds.to_s if seconds
        request["X-Generation-Run-ID"] = run_id.to_s
        request["X-Schedule-Generation-Progress-Token"] = progress_token
        request.body = JSON.generate(snapshot)
        response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                   open_timeout: 5, read_timeout: seconds ? seconds + 20 : nil, write_timeout: 10) do |http|
          http.request(request)
        end
        if response.code.to_i == 429
          error = JSON.parse(response.body)
          raise SolverBusy if error["error"] == "SOLVER_BUSY"
        end
        raise IOError, "scheduler returned HTTP #{response.code}" unless response.code.to_i == 200

        parsed = JSON.parse(response.body)
        raise TypeError, "scheduler response must be an object" unless parsed.is_a?(Hash) && parsed["status"]
        parsed
      end

      def solver_busy_retry_delay(busy_retries)
        base = [2**[busy_retries.to_i - 1, 5].min, 30].min
        base + SecureRandom.random_number(1..4)
      end

      def with_lease_heartbeat(run_id, worker_id, token_digest)
        interval = [Admin::Repos::ScheduleGenerationRunRepo::LEASE_SECONDS / 3.0, 1.0].max
        mutex = Mutex.new
        condition = ConditionVariable.new
        stopped = false
        heartbeat = Thread.new do
          loop do
            should_stop = mutex.synchronize do
              condition.wait(mutex, interval)
              stopped
            end
            break if should_stop

            unless repo.refresh_lease(id: run_id, worker_id:, progress_token_digest: token_digest)
              Hanami.app["logger"].warn("schedule generation lease lost", run_id:)
              break
            end
          rescue StandardError => error
            Hanami.app["logger"].warn("schedule generation lease heartbeat failed",
                                      exception_class: error.class.name)
          end
        end

        yield
      ensure
        if heartbeat
          mutex.synchronize do
            stopped = true
            condition.broadcast
          end
          heartbeat.join
        end
      end
    end
  end
end
