# frozen_string_literal: true

class Portal::Serializers::AcademicDegreeSerializer < Portal::Serializer
  set_type :academic_degree
  attributes :name, :short_name
end
