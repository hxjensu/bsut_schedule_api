# frozen_string_literal: true

class Portal::Serializers::Semesters::Index
  def call(semesters)
    Portal::Serializers::SemesterSerializer.new(semesters).serializable_hash.to_json
  end
end
