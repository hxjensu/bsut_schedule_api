# frozen_string_literal: true

module Admin
  module Actions
    module Concerns
      module ResponseHelpers
        def render_json(response, payload, status: 200)
          response.format = :json
          response.status = status
          response.body = payload.is_a?(String) ? payload : payload.to_json
        end

        def render_serialized(response, serializer, resource, status: 200, options: {})
          response.format = :json
          response.status = status
          if serializer.respond_to?(:call)
            response.body = serializer.call(resource)
          else
            response.body = serializer.new(resource, options).serializable_hash.to_json
          end
        end

        # Presenter-aware render: builds a PresenterContext from the live request
        # and delegates to the presenter's HATEOAS-enriched `call`.
        # Use this instead of `render_serialized` when injecting a Presenter dep.
        #
        # For collection resources (Array), also injects top-level pagination links
        # (links.self / links.first / links.prev / links.next) following JSON:API §7.
        def present(request, response, presenter, resource, status: 200)
          ctx  = build_presenter_context(request)
          json = presenter.call(resource, context: ctx)

          response.format = :json
          response.status = status

          if resource.is_a?(Array)
            hash     = JSON.parse(json, symbolize_names: true)
            page     = (request.params[:page]     || 1).to_i
            per_page = (request.params[:per_page] || 20).to_i
            base     = ctx.url(request.env.fetch("PATH_INFO", "/"))

            pag = { self:  "#{base}?page=#{page}&per_page=#{per_page}",
                    first: "#{base}?page=1&per_page=#{per_page}" }
            pag[:prev] = "#{base}?page=#{page - 1}&per_page=#{per_page}" if page > 1
            # Show next link when the page is full — client knows to stop when fewer items arrive.
            pag[:next] = "#{base}?page=#{page + 1}&per_page=#{per_page}" if resource.size >= per_page

            hash[:links] = pag
            response.body = hash.to_json
          else
            response.body = json
            record_audit_snapshot(resource) if status < 300
          end
        end

        private

        # Captures the just-written record's id and post-write state so the audit
        # trail (Admin::Actions::Concerns::Authorization#audit_write!, which runs as
        # an `after` hook once the response is already built) can record *which* row
        # a create touched — the route params carry no `:id` for creates — and what
        # it looks like now, instead of leaving entity_id/after_data always null.
        def record_audit_snapshot(resource)
          return unless resource.respond_to?(:id)

          Thread.current[Authorization::AUDIT_ENTITY_ID_KEY]  = resource.id
          Thread.current[Authorization::AUDIT_AFTER_DATA_KEY] = resource.respond_to?(:to_h) ? resource.to_h : nil
        end

        def build_presenter_context(request)
          account  = respond_to?(:current_account, true) ? current_account : nil
          auth     = respond_to?(:authorizer, true)       ? authorizer      : nil
          base_url = "#{request.env.fetch('rack.url_scheme', 'http')}://#{request.env.fetch('HTTP_HOST', 'localhost')}"

          APIGeteway::PresenterContext.new(
            base_url:        base_url,
            current_account: account,
            authorizer:      auth
          )
        end

        def handle_operation_result(response, result, serializer: nil, success_status: 200)
          if result.success?
            value = result.value!
            if serializer
              render_serialized(response, serializer, value, status: success_status)
            else
              payload = if value.is_a?(Array)
                          value.map { |v| v.respond_to?(:to_h) ? v.to_h : v }
                        elsif value.respond_to?(:to_h)
                          value.to_h
                        else
                          value
                        end
              render_json(response, payload, status: success_status)
            end
          else
            failure = result.failure
            case failure
            when Hash
              render_json(response, { errors: failure }, status: 422)
            when Array
              code, message = failure
              status = code == :not_found ? 404 : 422
              render_json(response, { errors: { code => message } }, status: status)
            when :not_found
              render_json(response, { error: 'not found' }, status: 404)
            else
              render_json(response, { errors: failure }, status: 422)
            end
          end
        end
      end
    end
  end
end
