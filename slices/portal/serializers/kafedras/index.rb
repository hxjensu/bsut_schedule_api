# frozen_string_literal: true

class Portal::Serializers::Kafedras::Index
  def call(kafedras)
    Portal::Serializers::KafedraSerializer.new(kafedras).serializable_hash.to_json
  end
end
