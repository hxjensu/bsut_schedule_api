# frozen_string_literal: true

require "jwt"
require "securerandom"

module APIGeteway
  module Auth
    # Stateless access-token codec. Signs/verifies short-lived JWTs (HS256) whose payload
    # carries the account id, role and resolved scopes. TokenResolver checks the
    # authorization-bearing claims against the active account row on each request so
    # revocations and scope changes take effect immediately.
    class TokenCodec
      Error = Class.new(StandardError)
      ExpiredError = Class.new(Error)
      InvalidError = Class.new(Error)

      ALGORITHM = "HS256"

      attr_reader :ttl

      def initialize(secret:, ttl:)
        raise ArgumentError, "jwt secret must be present" if secret.nil? || secret.empty?

        @secret = secret
        @ttl = Integer(ttl)
      end

      # claims example: { sub:, role:, scopes: { faculty_ids: [], kafedra_ids: [] } }
      def encode(claims, jti: SecureRandom.uuid)
        now = Time.now.to_i
        payload = claims.merge(jti: jti, iat: now, exp: now + ttl)
        JWT.encode(payload, @secret, ALGORITHM)
      end

      def decode(token)
        payload, = JWT.decode(token, @secret, true, algorithm: ALGORITHM)
        deep_symbolize(payload)
      rescue JWT::ExpiredSignature => e
        raise ExpiredError, e.message
      rescue JWT::DecodeError, JWT::VerificationError => e
        raise InvalidError, e.message
      end

      private

      def deep_symbolize(value)
        case value
        when Hash  then value.each_with_object({}) { |(k, v), acc| acc[k.to_sym] = deep_symbolize(v) }
        when Array then value.map { |v| deep_symbolize(v) }
        else value
        end
      end
    end
  end
end
