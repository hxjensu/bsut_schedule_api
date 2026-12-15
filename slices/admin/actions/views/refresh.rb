# frozen_string_literal: true

module Admin
  module Actions
    module Views
      class Refresh < Admin::Action
        # "views" has no WRITE_MATRIX entry, so this defaults to GLOBAL (super_admin
        # only) deliberately — refreshing a materialized view is a global infra
        # operation. Was `action: :write`, which isn't a real WRITE_MATRIX key either
        # way, but also isn't in WRITE_ACTIONS — silently skipping the audit trail
        # (security review 2026-07-12 P4).
        authorize_as resource: "views", action: :update

        include Deps[refresher: "mv.refresher"]

        def handle(_request, response)
          result = refresher.call

          if result.success?
            resource = Struct.new(:status).new(result.value!.to_s)
            render_serialized(response, Admin::Serializers::ViewRefreshSerializer, resource)
          else
            handle_operation_result(response, result)
          end
        end
      end
    end
  end
end
