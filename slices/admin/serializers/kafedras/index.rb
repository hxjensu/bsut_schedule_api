# frozen_string_literal: true

module Admin
  module Serializers
    module Kafedras
      class Index
        def call(kafedras)
          options = { include: [:faculty] }
          
          Admin::Serializers::KafedraSerializer.new(kafedras, options).serializable_hash.to_json
        end
      end
    end
  end
end