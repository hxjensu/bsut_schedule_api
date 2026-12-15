# frozen_string_literal: true

module Admin
  module Scheduling
    module Sse
      # Runs on a background thread per SSE client.
      # Subscribes to a per-faculty Redis channel and streams schedule load updates.
      #
      # Thread lifecycle:
      #   new(io:, ...) → start → loop (heartbeat + redis messages) → stop on disconnect
      #
      # Call `start` from the hijacking Puma thread; it immediately hands off to
      # Thread.new and returns the thread (caller does NOT join it).
      # Fiber-scheduler note (Phase 5 audit):
      # Each SSE client runs on a per-client background Thread with its own
      # dedicated Redis::Client connection (created via Redis.new inside the
      # thread — safe because redis-rb 5.x is thread-safe but NOT fiber-safe).
      # Path to Falcon/Async migration:
      #   Replace Thread.new { subscriber } with Async::Task.new { async_redis_subscribe }
      #   using an async-redis Subscription.  One Async reactor can then multiplex
      #   all SSE clients on a single thread instead of one thread per client.
      #   The heartbeat nested Thread also becomes a simple `task.async { loop { ... sleep } }`.
      class LoadBroadcaster
        HEARTBEAT_INTERVAL = 15 # seconds between keepalive comments
        SSE_CONTENT_TYPE   = "text/event-stream"

        # @param io           [IO]     hijacked raw socket (Rack env["rack.hijack_io"])
        # @param faculty_id   [Integer]
        # @param semester_id  [Integer]
        # @param redis_url    [String]  Settings redis URL for dedicated subscriber connection
        # @param compose_view [Admin::Load::ComposeView]
        # @param slr_repo     [Admin::Repos::StudyLoadRequirementRepo]
        # @param counter      [Concurrent::AtomicFixnum] shared concurrency cap counter
        # @param logger       [Logger]
        def initialize(io:, faculty_id:, semester_id:, redis_url:,
                       compose_view:, slr_repo:, counter:, logger: nil)
          @io           = io
          @faculty_id   = faculty_id
          @semester_id  = semester_id
          @redis_url    = redis_url
          @compose_view = compose_view
          @slr_repo     = slr_repo
          @counter      = counter
          @logger       = logger || Logger.new($stdout)
          @channel      = "schedule.load.faculty.#{faculty_id}"
        end

        # Starts the broadcaster on a new background thread.
        # @return [Thread]
        def start
          thread = Thread.new { run }
          thread.abort_on_exception = false
          thread.name = "sse_load_faculty_#{@faculty_id}"
          thread
        end

        private

        def run
          @redis = Redis.new(url: @redis_url)

          write_sse_headers
          send_snapshot
          subscribe_loop
        rescue => e
          @logger.error "[sse_load] failed faculty=#{@faculty_id} exception_class=#{e.class.name}"
        ensure
          cleanup
        end

        def write_sse_headers
          @io.write "HTTP/1.1 200 OK\r\n"
          @io.write "Content-Type: #{SSE_CONTENT_TYPE}\r\n"
          @io.write "Cache-Control: no-cache\r\n"
          @io.write "Connection: keep-alive\r\n"
          @io.write "\r\n"
          @io.flush
        end

        def send_snapshot
          requirements = @slr_repo.by_faculty(faculty_id: @faculty_id, semester_id: @semester_id)
          entries      = @compose_view.call(requirements: requirements, semester_id: @semester_id)
          payload      = entries.map { |e| serialize_entry(e) }
          write_event("load.snapshot", payload.to_json)
        end

        def subscribe_loop
          ticker = Thread.new do
            loop do
              sleep HEARTBEAT_INTERVAL
              write_heartbeat
            end
          rescue Errno::EPIPE, IOError
            # client disconnected; let main thread handle
          end

          @redis.subscribe(@channel) do |on|
            on.message { |_ch, raw| handle_message(raw) }
          end
        rescue Errno::EPIPE, IOError
          @logger.info "[sse_load] client disconnected faculty=#{@faculty_id}"
        ensure
          ticker&.kill
        end

        def handle_message(raw_message)
          data = JSON.parse(raw_message, symbolize_names: true)
          lr_id       = data[:load_requirement_id]
          semester_id = data[:semester_id] || @semester_id
          return unless lr_id

          requirement = @slr_repo.load_one_with_stream(lr_id)
          return if requirement.nil?

          entries = @compose_view.call(requirements: Array(requirement), semester_id: semester_id)
          return if entries.empty?

          write_event("load.updated", serialize_entry(entries.first).to_json)
        rescue StandardError => e
          @logger.warn "[sse_load] handle_message failed exception_class=#{e.class.name}"
        end

        def write_heartbeat
          @io.write ": keepalive\n\n"
          @io.flush
        rescue Errno::EPIPE, IOError
          raise
        end

        def write_event(event_type, data)
          @io.write "event: #{event_type}\ndata: #{data}\n\n"
          @io.flush
        rescue Errno::EPIPE, IOError
          raise # re-raise to break subscribe_loop
        end

        def serialize_entry(entry)
          req = entry.requirement
          {
            id:                         req.id,
            hours_assigned:             req.hours_assigned,
            hours_per_event:            req.hours_per_event,
            requires_consecutive_pairs: req.requires_consecutive_pairs,
            split_strategy:             req.split_strategy,
            activity_type:              Admin::Serializers::Load::Presenter.activity_type(req.activity_type),
            stream:                     Admin::Serializers::Load::Presenter.stream_ref(req.curriculum_stream),
            actual_hours:               entry.actual_hours,
            control_sum:                entry.control_sum,
            subgroup_hours:             entry.subgroup_hours,
            week_breakdown:             {
              both: entry.breakdown.fetch("both", 0),
              even: entry.breakdown.fetch("even", 0),
              odd:  entry.breakdown.fetch("odd", 0)
            }
          }
        end

        def cleanup
          @redis&.unsubscribe rescue nil
          @redis&.quit rescue nil
          @counter.decrement
          @logger.info "[sse_load] cleaned up faculty=#{@faculty_id}"
        end
      end
    end
  end
end
