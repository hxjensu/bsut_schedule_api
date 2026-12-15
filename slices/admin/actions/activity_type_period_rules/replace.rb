# frozen_string_literal: true

module Admin
  module Actions
    module ActivityTypePeriodRules
      class Replace < Admin::Action
        authorize_as resource: "activity_type_period_rules", action: :update

        include Deps[
          repo: "repos.activity_type_period_rule_repo",
          validation_contract: "contracts.activity_type_period_rules.replace_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rows = repo.replace!(request.params[:rules])
          render_json(response, { data: rows.map { |row| serialize(row) } })
        rescue Sequel::ForeignKeyConstraintViolation => e
          render_json(response, { errors: { rules: ["contains an unknown activity type"] } }, status: 422)
        rescue Sequel::UniqueConstraintViolation => e
          render_json(response, { errors: { rules: ["contains duplicate activity type and period"] } }, status: 422)
        end

        private

        def serialize(row)
          { id: row[:id], activity_type_id: row[:activity_type_id], period_kind: row[:period_kind] }
        end
      end
    end
  end
end
