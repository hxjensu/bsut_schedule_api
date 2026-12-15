# frozen_string_literal: true

class Portal::Serializers::PostSerializer < Portal::Serializer
  set_type :post
  attributes :name, :short_name
end
