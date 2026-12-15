# frozen_string_literal: true

module Portal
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
