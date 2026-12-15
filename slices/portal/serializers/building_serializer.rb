# frozen_string_literal: true

class Portal::Serializers::BuildingSerializer < Portal::Serializer
  set_type :building
  attributes :number
end
