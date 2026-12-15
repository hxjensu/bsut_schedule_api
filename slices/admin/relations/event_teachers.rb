# frozen_string_literal: true

module Admin
  module Relations
    class EventTeachers < Admin::DB::Relation
      schema :event_teachers, infer: true do 
        associations do 
          belongs_to :schedule_event, foreign_key: :event_id
          belongs_to :teacher_on_kafedra
        end
      end
    end
  end
end
