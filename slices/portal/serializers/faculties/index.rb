# frozen_string_literal: true

class Portal::Serializers::Faculties::Index
  def call(faculties)
    Portal::Serializers::FacultySerializer.new(faculties).serializable_hash.to_json
  end
end
