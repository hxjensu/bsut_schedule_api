# frozen_string_literal: true

class Portal::Serializers::FacultySerializer < Portal::Serializer
  set_type :faculty
  attributes :name, :short_name
end
