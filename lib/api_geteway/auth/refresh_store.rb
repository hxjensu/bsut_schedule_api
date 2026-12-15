# frozen_string_literal: true

require "securerandom"
require "json"

module APIGeteway
  module Auth
    # Opaque refresh tokens and their account index are mutated atomically in Redis.
    class RefreshStore
      PREFIX = "refresh"
      SET_PREFIX = "refresh_set:"

      ISSUE = <<~LUA.freeze
        redis.call('SETEX', KEYS[1], ARGV[2], ARGV[1])
        redis.call('SADD', KEYS[2], KEYS[1])
        redis.call('EXPIRE', KEYS[2], ARGV[2])
        return 1
      LUA

      ROTATE = <<~LUA.freeze
        local account = redis.call('GET', KEYS[1])
        if not account then return nil end
        local ok, record = pcall(cjson.decode, account)
        if not ok or type(record) ~= 'table' or type(record.id) ~= 'string' or type(record.version) ~= 'number' or record.version < 1 or record.version ~= math.floor(record.version) then
          redis.call('DEL', KEYS[1])
          return nil
        end
        local account_set = ARGV[2] .. record.id
        redis.call('DEL', KEYS[1])
        redis.call('SREM', account_set, KEYS[1])
        redis.call('SETEX', KEYS[2], ARGV[1], account)
        redis.call('SADD', account_set, KEYS[2])
        redis.call('EXPIRE', account_set, ARGV[1])
        return account
      LUA

      REVOKE = <<~LUA.freeze
        local account = redis.call('GET', KEYS[1])
        if not account then return 0 end
        redis.call('DEL', KEYS[1])
        local ok, record = pcall(cjson.decode, account)
        if ok and type(record) == 'table' and type(record.id) == 'string' then
          redis.call('SREM', ARGV[1] .. record.id, KEYS[1])
        else
          redis.call('SREM', ARGV[1] .. account, KEYS[1])
        end
        return 1
      LUA

      REVOKE_ALL = <<~LUA.freeze
        local tokens = redis.call('SMEMBERS', KEYS[1])
        for _, token in ipairs(tokens) do redis.call('DEL', token) end
        redis.call('DEL', KEYS[1])
        return #tokens
      LUA

      def initialize(redis:, ttl:)
        @redis = redis
        @ttl = Integer(ttl)
      end

      def issue(account_id, session_version:)
        raise ArgumentError, "invalid session version" unless session_version.is_a?(Integer) && session_version.positive?
        token = SecureRandom.urlsafe_base64(48)
        @redis.eval(ISSUE, keys: [key(token), set_key(account_id)], argv: [JSON.generate(id: account_id.to_s, version: session_version), @ttl])
        token
      end

      def fetch(token)
        return nil if blank?(token)

        record = JSON.parse(@redis.get(key(token)).to_s)
        record["id"] if record.is_a?(Hash)
      rescue JSON::ParserError
        nil
      end

      def revoke(token)
        return false if blank?(token)

        @redis.eval(REVOKE, keys: [key(token)], argv: [SET_PREFIX]).to_i.positive?
      end

      def rotate(token)
        return nil if blank?(token)

        new_token = SecureRandom.urlsafe_base64(48)
        value = @redis.eval(ROTATE, keys: [key(token), key(new_token)], argv: [@ttl, SET_PREFIX])
        return nil unless value

        record = JSON.parse(value)
        [record.fetch("id"), new_token, record.fetch("version")]
      end

      def revoke_all_for_account(account_id)
        @redis.eval(REVOKE_ALL, keys: [set_key(account_id)], argv: [])
      end

      private

      def key(token) = "#{PREFIX}:#{token}"
      def set_key(account_id) = "#{SET_PREFIX}#{account_id}"
      def blank?(token) = token.nil? || token.to_s.empty?
    end
  end
end
