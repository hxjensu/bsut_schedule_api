# frozen_string_literal: true

class Portal::Serializers::Teachers::Schedule
  def call(resource)
    Portal::Serializers::OccurrenceWindowSerializer.call(resource[:window], semesters: resource[:semesters])
  end
end
