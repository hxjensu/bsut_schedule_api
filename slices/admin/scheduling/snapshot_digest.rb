# frozen_string_literal: true

require "digest"
require "json"

module Admin
  module Scheduling
    module SnapshotDigest
      module_function

      def call(snapshot)
        Digest::SHA256.hexdigest(JSON.generate(canonicalize(snapshot)))
      end

      def canonicalize(value)
        case value
        when Hash
          value.keys.sort_by(&:to_s).to_h { |key| [key.to_s, canonicalize(value[key])] }
        when Array
          value.map { |item| canonicalize(item) }
        else
          value
        end
      end
    end
  end
end
