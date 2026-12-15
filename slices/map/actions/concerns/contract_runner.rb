# frozen_string_literal: true

module Map
  module Actions
    module Concerns
      module ContractRunner
        # Any array nested anywhere in a request body larger than this is rejected before
        # dry-validation's schema coercion ever walks it — see admin's ContractRunner for
        # the full rationale (same pattern, duplicated per-slice).
        MAX_ARRAY_LENGTH = 500

        def validate_with(contract, params)
          if (path = oversized_array_path(params))
            return [false, { path => ["array exceeds maximum allowed length (#{MAX_ARRAY_LENGTH})"] }]
          end

          validation = contract.call(params)
          return [true, validation] if validation.success?
          [false, validation.errors.to_h]
        end

        def validate_or_render(contract, params, response)
          if (path = oversized_array_path(params))
            response.format = :json
            response.status = 422
            response.body = { error: 'bad parameters', messages: { path => ["array exceeds maximum allowed length (#{MAX_ARRAY_LENGTH})"] } }.to_json
            return false
          end

          validation = contract.call(params)
          return true unless validation.failure?
          response.format = :json
          response.status = 422
          response.body = { error: 'bad parameters', messages: validation.errors.to_h }.to_json
          false
        end

        private

        def oversized_array_path(value, path = nil)
          case value
          when Array
            return path || "params" if value.length > MAX_ARRAY_LENGTH

            value.each_with_index do |item, index|
              found = oversized_array_path(item, "#{path}[#{index}]")
              return found if found
            end
            nil
          when Hash
            value.each do |key, item|
              found = oversized_array_path(item, path ? "#{path}.#{key}" : key.to_s)
              return found if found
            end
            nil
          end
        end
      end
    end
  end
end
