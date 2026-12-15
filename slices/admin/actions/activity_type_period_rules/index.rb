# frozen_string_literal: true

module Admin
  module Actions
    module ActivityTypePeriodRules
      class Index < Admin::Action
        authorize_as resource: "activity_type_period_rules", action: :read

        include Deps[
          repo: "repos.activity_type_period_rule_repo",
          validation_contract: "contracts.activity_type_period_rules.index_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rows = repo.all
          render_json(response, { data: rows.map { |row| serialize(row) } })
        end

        private

        def serialize(row)
          {
            id: row[:id],
            activity_type_id: row[:activity_type_id],
            activity_type: row[:activity_type] && {
              id: row[:activity_type][:id],
              name: row[:activity_type][:name],
              short_name: row[:activity_type][:short_name]
            },
            period_kind: row[:period_kind]
          }
        end
      end
    end
  end
end
