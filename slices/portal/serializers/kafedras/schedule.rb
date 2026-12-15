# frozen_string_literal: true

# meta.semester is always null here (design decision D7 — a kafedra spans
# group-semesters with different windows, so there is no single semester).
class Portal::Serializers::Kafedras::Schedule
  def call(resource)
    Portal::Serializers::OccurrenceWindowSerializer.call(resource[:window])
  end
end
