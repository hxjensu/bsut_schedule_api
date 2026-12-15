# frozen_string_literal: true

module Admin
  module Serializers
    module StudyLoadRequirements
      # Serializes the Admin::Repos::DeleteSnapshot returned by
      # StudyLoadRequirementRepo#delete_with_snapshot.
      #
      # Response shape:
      #   {
      #     "data": {
      #       "id": 42,
      #       "requirement": { <SLR scalar attrs + activity_type + stream summary> },
      #       "cascaded": {
      #         "teaching_assignments":      [ids],
      #         "assignment_room_references": [ids],
      #         "schedule_events":           [ids],
      #         "event_teachers":            [ids]
      #       }
      #     }
      #   }
      class Deleted
        def call(snapshot)
          req = snapshot.requirement
          cs  = req.curriculum_stream

          {
            data: {
              id:          req.id,
              requirement: {
                id:                        req.id,
                hours_per_event:           req.hours_per_event,
                hours_assigned:            req.hours_assigned,
                requires_consecutive_pairs: req.requires_consecutive_pairs,
                split_strategy:            req.split_strategy,
                activity_type: {
                  id:         req.activity_type.id,
                  name:       req.activity_type.name,
                  short_name: req.activity_type.short_name
                },
                stream: stream_summary(cs)
              },
              cascaded: {
                teaching_assignments:       snapshot.cascaded_assignment_ids,
                assignment_room_references: snapshot.cascaded_room_reference_ids,
                schedule_events:            snapshot.cascaded_event_ids,
                event_teachers:             snapshot.cascaded_event_teacher_ids
              }
            }
          }.to_json
        end

        private

        def stream_summary(cs)
          return nil if cs.nil?

          {
            id:         cs.id,
            subject:    cs.subject && { id: cs.subject.id, name: cs.subject.name },
            kafedra:    cs.kafedra && { id: cs.kafedra.id, name: cs.kafedra.name },
            group_semester_id: cs.group_semester_id
          }
        end
      end
    end
  end
end
