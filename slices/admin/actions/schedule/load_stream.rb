# frozen_string_literal: true

require "concurrent"

module Admin
  module Actions
    module Schedule
      # GET /admin/schedule/load/stream?semester_id=<id>&faculty_id=<id>
      #
      # Server-Sent Events stream — pushes load-overview updates to admin clients.
      # Hijacks the Rack socket and hands it to a LoadBroadcaster background thread,
      # releasing the Puma pool thread immediately.
      #
      # Concurrency cap: SSE_MAX_CONNECTIONS concurrent streams.
      # Returns 503 when cap is exceeded.
      class LoadStream < Admin::Action
        authorize_as resource: "load_overview", action: :read

        include Deps[
          slr_repo:            "repos.study_load_requirement_repo",
          compose_view:        "load.compose_view",
          validation_contract: "contracts.load.stream_contract"
        ]

        SSE_MAX_CONNECTIONS = 50
        STREAM_COUNTER      = Concurrent::AtomicFixnum.new(0)

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          if STREAM_COUNTER.value >= SSE_MAX_CONNECTIONS
            response.status = 503
            response.headers["Retry-After"] = "30"
            response.body = { error: "Too many concurrent SSE connections" }.to_json
            return
          end

          STREAM_COUNTER.increment

          faculty_id  = request.params[:faculty_id].to_i
          semester_id = request.params[:semester_id].to_i
          redis_url   = Hanami.app["settings"].redis_url

          rack_hijack = request.env["rack.hijack"]
          unless rack_hijack
            STREAM_COUNTER.decrement
            response.status = 501
            response.body = { error: "Server does not support streaming" }.to_json
            return
          end

          begin
            rack_hijack.call
            io = request.env["rack.hijack_io"]

            Admin::Scheduling::Sse::LoadBroadcaster.new(
              io:           io,
              faculty_id:   faculty_id,
              semester_id:  semester_id,
              redis_url:    redis_url,
              compose_view: compose_view,
              slr_repo:     slr_repo,
              counter:      STREAM_COUNTER,
              logger:       Hanami.app["logger"]
            ).start

            # Broadcaster owns the socket now; return an empty body so Hanami/Puma
            # does not attempt to write any response to the hijacked IO.
            response.status = 200
            response.body   = []
          rescue StandardError => e
            STREAM_COUNTER.decrement
            Hanami.app["logger"].error(
              "LoadStream: streaming setup failed",
              exception_class: e.class.name
            )
            response.status = 500
            response.body   = { error: "Streaming setup failed" }.to_json
          end
        end
      end
    end
  end
end
