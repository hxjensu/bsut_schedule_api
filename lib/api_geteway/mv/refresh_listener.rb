# frozen_string_literal: true

require "pg"

module APIGeteway
  module Mv
    # Listens on the `mv_refresh` pg_notify channel (fired by the
    # trg_excel_files_mv_refresh trigger) and issues REFRESH MATERIALIZED VIEW
    # CONCURRENTLY for all three summary MVs.
    #
    # Requires a dedicated PG connection — LISTEN state is connection-scoped and
    # cannot be shared with the ROM connection pool.
    #
    # Fiber-scheduler note (Phase 5 audit):
    #   This thread holds a long-lived blocking PG connection via
    #   `wait_for_notify`.  Under Puma threads this is correct: the thread
    #   blocks on the PG socket without consuming a Puma slot.
    #   IF the app migrates to Falcon (fiber-per-request), this thread must
    #   be replaced with an `Async::Task` using an `async-postgres`-compatible
    #   connection, or kept as an isolated thread that does NOT enter the
    #   Async fiber reactor.  Do NOT `Async { listener.run }` without first
    #   making `wait_for_notify` fiber-scheduler-aware.
    class RefreshListener
      CHANNEL   = "mv_refresh"
      MV_NAMES  = %w[mv_teaching_load mv_teacher_time_constraints mv_room_reservations].freeze
      WAIT_SECS = 30

      def initialize(database_url:, logger: nil)
        @database_url  = database_url
        @logger        = logger || Logger.new($stdout)
        @stop_requested = false
      end

      # Signal the listener to stop after the current wait_for_notify cycle.
      # The run loop checks @stop_requested before and after each wait, so the
      # thread exits within WAIT_SECS + processing time.
      def stop!
        @stop_requested = true
      end

      def run
        database_url = ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.database_url : @database_url
        conn = PG.connect(database_url)
        conn.exec("LISTEN #{CHANNEL}")
        @logger.info "[mv_listener] LISTEN #{CHANNEL} — waiting for notify"

        loop do
          break if @stop_requested

          if ENV["DISCOVERY_ENABLED"] == "1" && MilkDiscovery.database_url != database_url
            conn.close
            database_url = MilkDiscovery.database_url
            conn = PG.connect(database_url)
            conn.exec("LISTEN #{CHANNEL}")
          end
          conn.wait_for_notify(WAIT_SECS) do |channel, _pid, payload|
            break if @stop_requested

            @logger.info "[mv_listener] notification received channel=#{channel}"
            refresh_all(conn)
          end

          break if @stop_requested
        end
      rescue Interrupt, SignalException
        @logger.info "[mv_listener] interrupt received, shutting down"
      rescue StandardError => e
        @logger.error "[mv_listener] PG error: #{e.class} — reconnecting in 5s"
        sleep 5
        retry unless @stop_requested
      ensure
        conn&.exec("UNLISTEN #{CHANNEL}") rescue nil
        conn&.close
        @logger.info "[mv_listener] stopped"
      end

      private

      def refresh_all(conn)
        MV_NAMES.each do |mv|
          conn.exec("REFRESH MATERIALIZED VIEW CONCURRENTLY #{mv}")
          @logger.info "[mv_listener] refreshed #{mv}"
        end
      rescue StandardError => e
        @logger.error "[mv_listener] refresh failed exception_class=#{e.class.name}"
      end
    end
  end
end
