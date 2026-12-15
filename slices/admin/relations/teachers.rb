# frozen_string_literal: true

require "api_geteway/queries/occurrence_filter"

module Admin
  module Relations
    class Teachers < Admin::DB::Relation
      schema :teachers, infer: true do 
        associations do
          belongs_to :post
          belongs_to :academic_degree
          belongs_to :academic_title

          has_many :teacher_on_kafedras
          has_many :kafedras, through: :teacher_on_kafedras
        end
      end

      # COALESCE keeps teachers with NULL middle_name searchable (|| propagates NULL),
      # and the ILIKE arm matches short prefixes that stay below the pg_trgm
      # similarity threshold against a full FIO string.
      def search_by_fio(query)
        fio_sql = "(last_name || ' ' || first_name || ' ' || COALESCE(middle_name, ''))"
        where(Sequel.lit("#{fio_sql} % ? OR #{fio_sql} ILIKE ?", query, "%#{query}%"))
          .order(Sequel.lit("similarity(#{fio_sql}, ?) DESC", query))
      end
      
      def has_occupied?(teacher_on_kafedra_id:, week_type_id:, day_of_week:, time_slot_id:, semester_id: nil,
                        specific_date: nil, except_event_id: nil)
        query = schedule_events
          .exclude(Sequel[:schedule_events][:status] => "cancelled")
          .join(:event_teachers, event_id: :id)
          .join(:study_load_requirements, id: Sequel[:schedule_events][:load_requirement_id])
          .join(:curriculum_streams, id: Sequel[:study_load_requirements][:stream_id])
          .join(:student_group_semesters, id: Sequel[:curriculum_streams][:group_semester_id])
          .where(
            Sequel[:event_teachers][:teacher_on_kafedra_id] => teacher_on_kafedra_id,
            Sequel[:schedule_events][:time_slot_id] => time_slot_id
          )
          .where(APIGeteway::Queries::OccurrenceFilter.condition(day_of_week: day_of_week, week_type_id: week_type_id, specific_date: specific_date))

        query = query.where(Sequel[:student_group_semesters][:semester_id] => semester_id) if semester_id
        query = query.exclude(Sequel[:schedule_events][:id] => except_event_id) if except_event_id
        query.exist?
      end
    end
  end
end
