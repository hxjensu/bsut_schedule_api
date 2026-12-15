# frozen_string_literal: true

ROM::SQL.migration do
  up do
    alter_table :student_group_semester_periods do
      drop_constraint :sgsp_period_kind_check
      add_constraint(:sgsp_period_kind_check) { period_kind =~ %w[semester lecture_week credit_week exam_session] }
    end
  end

  down do
    run "DELETE FROM student_group_semester_periods WHERE period_kind = 'semester'"

    alter_table :student_group_semester_periods do
      drop_constraint :sgsp_period_kind_check
      add_constraint(:sgsp_period_kind_check) { period_kind =~ %w[lecture_week credit_week exam_session] }
    end
  end
end
