# frozen_string_literal: true

require "api_geteway/queries/occurrence_filter"

module Admin
  module Relations
    class StudentGroups < Admin::DB::Relation
      schema :student_groups, infer: true do 
        associations do 
          belongs_to :speciality

          has_many :student_group_semesters, foreign_key: :group_id
        end
      end

      def has_occupied?(group_id:, week_type_id:, day_of_week:, time_slot_id:, target_subgroup: 0, semester_id: nil,
                       specific_date: nil, except_event_id: nil)
        query = schedule_events
          .exclude(Sequel[:schedule_events][:status] => "cancelled")
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .join(:student_group_semesters, id: Sequel[:curriculum_streams][:group_semester_id])
          .where(
            Sequel[:student_group_semesters][:group_id] => group_id,
            Sequel[:schedule_events][:time_slot_id] => time_slot_id
          )
          .where(APIGeteway::Queries::OccurrenceFilter.condition(day_of_week: day_of_week, week_type_id: week_type_id, specific_date: specific_date))

        query = query.where(Sequel[:student_group_semesters][:semester_id] => semester_id) if semester_id
        query = query.exclude(Sequel[:schedule_events][:id] => except_event_id) if except_event_id

        if target_subgroup == 0
          query.exist?
        else
          query.where(Sequel[:schedule_events][:subgroup_number] => [0, target_subgroup]).exist?
        end
      end
    end
  end
end
