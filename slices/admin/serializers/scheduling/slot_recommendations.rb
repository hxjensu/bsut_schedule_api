# frozen_string_literal: true

module Admin
  module Serializers
    module Scheduling
      # Callable serializer for POST /admin/schedule_recommendations responses.
      # Consumes Array<Values::SlotRecommendationGroup> and produces a JSON object
      # where each group carries human-readable display metadata alongside the
      # machine-readable accept payload (ready to POST to /from_recommendation).
      #
      # Sub-projections (stream, activity_type, subject, kafedra, group_semester) are
      # delegated to Admin::Serializers::Load::Presenter for consistency with the
      # load-overview and SSE serializers.
      class SlotRecommendations
        def call(groups)
          { data: groups.map { |g| serialize_group(g) } }.to_json
        end

        private

        def serialize_group(group)
          req    = group.requirement
          stream = req.curriculum_stream

          {
            load_requirement_id: req.id,
            **Admin::Serializers::Load::Presenter.requirement_attrs(req),
            # Top-level :subject kept for backward compatibility; also available nested under :stream.
            subject:        Admin::Serializers::Load::Presenter.subject(stream&.subject),
            activity_type:  Admin::Serializers::Load::Presenter.activity_type(req.activity_type),
            stream:         Admin::Serializers::Load::Presenter.stream(stream),
            actual_hours:   group.actual_hours,
            control_sum:    group.control_sum,
            requires_split: group.requires_split,
            subgroup_number: group.subgroup_number,
            teachers:       group.teachers.map { |ta| serialize_teacher(ta) },
            placements:     group.placements.map { |p| serialize_placement(p, group.room_info) }
          }
        end

        def serialize_teacher(ta)
          tok     = ta.teacher_on_kafedra
          teacher = tok&.teacher
          {
            teacher_on_kafedra_id: ta.teacher_on_kafedra_id,
            id:                    teacher&.id,
            last_name:             teacher&.last_name,
            first_name:            teacher&.first_name,
            middle_name:           teacher&.middle_name
          }
        end

        def serialize_placement(rec, room_info)
          room = room_info[rec.room_id] || {}
          {
            score:                    rec.score,
            day_of_week:              rec.day_of_week,
            time_slot_id:             rec.time_slot_id,
            call_number:              rec.call_number,
            week_type_id:             rec.week_type_id,
            week_type_code:           rec.week_type_code,
            room_id:                  rec.room_id,
            room_name:                room[:name],
            room_number:              room[:number],
            teacher_on_kafedra_ids:   rec.teacher_on_kafedra_ids,
            load_requirement_ids:     rec.load_requirement_ids,
            group_semester_ids:       rec.group_semester_ids,
            pair_event_id:            rec.pair_event_id,
            is_day_edge:              rec.is_day_edge,
            week_type_recommendation: rec.week_type_recommendation,
            subgroup_number:          rec.subgroup_number
          }
        end
      end
    end
  end
end
