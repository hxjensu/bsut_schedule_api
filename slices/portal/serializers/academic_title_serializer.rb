# frozen_string_literal: true

class Portal::Serializers::AcademicTitleSerializer < Portal::Serializer
  set_type :academic_title
  attributes :name, :short_name
end
