# frozen_string_literal: true

module Admin
  module Serializers
    module Teachers
      class Kafedra
        def call(kafedras)          
          Admin::Serializers::KafedraSerializer.new(kafedras).serializable_hash.to_json
        end
      end
    end
  end
end