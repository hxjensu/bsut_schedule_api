# frozen_string_literal: true

module Admin
  module Serializers
    module Posts
      class Index
        def call(resource)
          Admin::Serializers::PostSerializer.new(resource).serializable_hash.to_json
        end
      end
    end
  end
end
