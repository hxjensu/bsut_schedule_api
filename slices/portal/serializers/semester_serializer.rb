# frozen_string_literal: true

class Portal::Serializers::SemesterSerializer < Portal::Serializer
  set_type :semester
  attributes :number, :start_year, :end_year
end
