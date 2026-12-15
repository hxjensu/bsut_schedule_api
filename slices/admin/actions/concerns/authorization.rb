# frozen_string_literal: true

module Admin
  module Actions
    module Concerns
      # Wires authorization into every admin action: a `before` hook enforces the write
      # policy (reads pass through), and an `after` hook publishes an audit event for
      # successful writes. The (resource, action) pair is inferred from the action class
      # name by Admin::Action and can be overridden with `authorize_as`.
      module Authorization
        # Action instances are shared/frozen across requests (see
        # APIGeteway::Auth::TokenResolver's Thread-safety note), so per-request audit
        # state can't live in instance variables — it's threaded through Thread.current,
        # written by ResponseHelpers#record_audit_snapshot (or directly by the upload
        # actions, which don't go through `present`) and consumed + cleared here.
        AUDIT_ENTITY_ID_KEY   = :api_geteway_audit_entity_id
        AUDIT_BEFORE_DATA_KEY = :api_geteway_audit_before_data
        AUDIT_AFTER_DATA_KEY  = :api_geteway_audit_after_data

        def self.included(base)
          base.before :authorize_request!
          # `TokenAuthentication#clear_current_account` is also an `after` hook (registered
          # earlier via `include APIGeteway::Auth::TokenAuthentication` in Admin::Action) and
          # `after` callbacks run in registration order — so a plain `after :audit_write!`
          # would run *after* the thread-local account has already been cleared, losing
          # `current_account` for the audit event. `prepend_after` puts this at the front of
          # the after-chain so it always runs before any cleanup hook, regardless of include order.
          base.prepend_after :audit_write!
        end

        private

        def authorize_request!(request, _response)
          descriptor = self.class.authorization_descriptor
          authorizer.authorize!(
            current_account,
            resource: descriptor[:resource],
            action: descriptor[:action],
            # A `:create` never identifies an existing row, even when the route's `:id`
            # segment is populated (nested-under-parent routes like `.../schedule_events/:id/transfers`
            # carry the *parent's* id there) — forcing params-based owner resolution avoids
            # ScopeResolver#owners_for looking up the wrong table by the wrong id.
            id: descriptor[:action] == :create ? nil : request.params[:id],
            params: request.params.to_h
          )
          capture_audit_before(request, descriptor) if %i[update delete].include?(descriptor[:action])
        rescue Admin::Authorization::Forbidden
          log_permission_denied(request, descriptor)
          halt 403, { error: "forbidden" }.to_json
        end

        # A first-class security event, not just a 403 line in the generic access log —
        # 403s are also excluded from audit_logs by design (see audit_write! below, which
        # only fires for successful writes), so this is the only queryable record of "who
        # has been probing for access they don't have" (security review 2026-07-12 §5/6).
        def log_permission_denied(request, descriptor)
          Hanami.app["logger"].warn(
            "permission_denied",
            account_id: current_account&.id,
            role:       current_account&.role,
            resource:   descriptor[:resource],
            action:     descriptor[:action],
            ip:         APIGeteway::Observability::ClientIp.resolve(request.env),
            request_id: request.env["HTTP_X_REQUEST_ID"]
          )
        end

        WRITE_ACTIONS = %i[create update delete].freeze

        def audit_write!(request, response)
          descriptor = self.class.authorization_descriptor
          return unless WRITE_ACTIONS.include?(descriptor[:action])
          return if response.status >= 400

          logger = audit_logger
          return unless logger

          # `:id` is absent from the route for creates — prefer the id of the record
          # `present` just wrote (see ResponseHelpers#record_audit_snapshot) so create
          # events are traceable to a specific row instead of recording entity_id: nil.
          entity_id = Thread.current[AUDIT_ENTITY_ID_KEY] || request.params[:id]
          if Thread.current[AUDIT_AFTER_DATA_KEY].nil? && descriptor[:action] != :delete
            snapshot = audit_snapshot(descriptor[:resource], entity_id)
            Thread.current[AUDIT_AFTER_DATA_KEY] = snapshot if snapshot
          end

          bus = Admin::Events::Bus.new
          bus.subscribe(
            "admin.resource.written",
            Admin::Events::AuditListener.new(logger: logger, audit_log_repo: audit_log_repo)
          )
          bus.publish(
            "admin.resource.written",
            account_id:  current_account&.id,
            resource:    descriptor[:resource],
            action:      descriptor[:action],
            id:          entity_id,
            status:      response.status,
            before_data: Thread.current[AUDIT_BEFORE_DATA_KEY],
            after_data:  Thread.current[AUDIT_AFTER_DATA_KEY],
            ip_address:  APIGeteway::Observability::ClientIp.resolve(request.env)
          )

          # Publish to SSE channel for real-time admin notifications
          Admin::Events::RedisPublisher.new(redis: Hanami.app["redis"]).call(
            resource:   descriptor[:resource],
            action:     descriptor[:action],
            id:         entity_id,
            account_id: current_account&.id,
          )
        rescue StandardError => e
          # Auditing must never break the actual write, but a swallowed failure here
          # means an admin action leaves zero trace in audit_logs with no visibility
          # that it happened — at minimum, surface it in the general application log.
          audit_logger&.error("[audit_write!] failed to record audit event",
                               exception_class: e.class.name)
          nil
        ensure
          # Prevent Thread-local leakage across pooled Puma threads, mirroring
          # TokenResolver#clear_current_account.
          Thread.current[AUDIT_ENTITY_ID_KEY]   = nil
          Thread.current[AUDIT_BEFORE_DATA_KEY] = nil
          Thread.current[AUDIT_AFTER_DATA_KEY]  = nil
        end

        AUDIT_RELATION_OVERRIDES = {
          "schedule_publication" => "schedule_generation_runs",
          "me_room_reservations" => "room_reservations"
        }.freeze

        def capture_audit_before(request, descriptor)
          snapshot = audit_snapshot(descriptor[:resource], request.params[:id])
          Thread.current[AUDIT_BEFORE_DATA_KEY] = snapshot if snapshot
        rescue StandardError => e
          audit_logger&.warn("[audit] before snapshot unavailable", resource: descriptor[:resource], exception_class: e.class.name)
        end

        def audit_snapshot(resource, id)
          return nil if id.nil? || id.to_s.empty?

          relation_name = AUDIT_RELATION_OVERRIDES.fetch(resource.to_s, resource.to_s)
          relation = Admin::Slice["relations.#{relation_name}"]
          row = relation.where(id: id).first
          row&.to_h
        rescue StandardError
          nil
        end

        def audit_logger
          Hanami.app["logger"]
        rescue StandardError
          nil
        end

        def audit_log_repo
          Admin::Slice["repos.audit_log_repo"]
        rescue StandardError
          nil
        end
      end
    end
  end
end
