# frozen_string_literal: true

class Portal::Serializers::KafedraSerializer < Portal::Serializer
  set_type :kafedra
  attributes :name, :short_name, :faculty_id
end
