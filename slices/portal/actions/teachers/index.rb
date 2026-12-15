# frozen_string_literal: true

module Portal
  module Actions
    module Teachers
      class Index < Portal::Action
        include Deps[
          repo:                "repos.teacher_repo",
          validation_contract: "contracts.teachers.index_contract",
          serializer:          "serializers.teachers.index"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teachers = if request.params[:q].to_s.strip.length > 0
                       repo.search_by_fio(request.params[:q])
                     else
                       repo.all_recent(
                         page:     (request.params[:page] || 1).to_i,
                         per_page: (request.params[:per_page] || 20).to_i
                       )
                     end
          render_serialized(response, serializer, teachers)
        end
      end
    end
  end
end
