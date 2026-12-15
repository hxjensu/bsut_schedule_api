# frozen_string_literal: true

class Portal::Serializers::Teachers::Index
  def call(teachers)
    options = { include: [:post, :academic_degree, :academic_title] }

    Portal::Serializers::TeacherSerializer.new(teachers, options).serializable_hash.to_json
  end
end
