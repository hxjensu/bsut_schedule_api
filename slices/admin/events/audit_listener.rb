# auto_register: false
# frozen_string_literal: true

module Admin
  module Events
    # Records who changed what. Subscribed to "admin.resource.written". Writes a
    # structured line through the app logger synchronously (cheap, in-process), and
    # persists a durable row to `audit_logs` off the request thread via the shared
    # APIGeteway::Background::Dispatcher — a parallel DB write would otherwise add
    # latency to every write request, so it never happens inline.
    class AuditListener
      def initialize(logger:, audit_log_repo: nil, dispatcher: APIGeteway::Background::Dispatcher.new)
        @logger = logger
        @audit_log_repo = audit_log_repo
        @dispatcher = dispatcher
      end

      def call(event)
        @logger.info(
          "[admin.audit] account=#{event[:account_id]} action=#{event[:action]} " \
          "resource=#{event[:resource]} id=#{event[:id]} status=#{event[:status]}"
        )

        persist(event) if @audit_log_repo
      end

      private

      def persist(event)
        repo = @audit_log_repo
        logger = @logger
        entity_id = event[:id]
        numeric_entity_id = Integer(entity_id.to_s, 10, exception: false) if entity_id.to_s.match?(/\A\d+\z/)
        after_data = event[:after_data]
        if !entity_id.nil? && numeric_entity_id.nil?
          after_data = after_data.is_a?(Hash) ? after_data : { "record" => after_data }
          after_data = after_data.merge("resource_id" => entity_id.to_s)
        end

        @dispatcher.dispatch do
          repo.record(
            user_id:     event[:account_id],
            action:      "#{event[:resource]}.#{event[:action]}",
            entity_type: event[:resource].to_s,
            entity_id:   numeric_entity_id,
            before_data: event[:before_data],
            after_data:  after_data,
            ip_address:  event[:ip_address]
          )
        rescue StandardError => e
          logger.error("[admin.audit] failed to persist audit_logs row exception_class=#{e.class.name}")
        end
      end
    end
  end
end
