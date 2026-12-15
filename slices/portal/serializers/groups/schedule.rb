# frozen_string_literal: true

class Portal::Serializers::Groups::Schedule
  def call(resource)
    Portal::Serializers::OccurrenceWindowSerializer.call(resource[:window], semester: resource[:semester])
  end
end
