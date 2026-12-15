# frozen_string_literal: true

class Portal::Serializers::Groups::Now
  def call(resource)
    Portal::Serializers::GroupNowSerializer.new(resource).serializable_hash.to_json
  end
end
