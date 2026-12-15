# frozen_string_literal: true

module Admin
  module Relations
    class TeacherScheduleWishes < Admin::DB::Relation
      schema :teacher_schedule_wishes, infer: true
    end
  end
end
