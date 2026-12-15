# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      class AdmissionYears < Admin::Action
        authorize_as resource: "student_groups", action: :read
        include Deps[repo: "repos.student_group_repo"]

        def handle(_request, response)
          render_json(response, { data: repo.admission_years.map { |year| { id: year.to_s, type: "admission_year", attributes: { year: year } } } }, status: 200)
        end
      end
    end
  end
end
