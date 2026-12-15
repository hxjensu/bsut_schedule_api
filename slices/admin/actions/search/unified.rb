# frozen_string_literal: true

module Admin
  module Actions
    module Search
      class Unified < Admin::Action
        include Deps[
          subject_repo: "repos.subject_repo",
          kafedra_repo: "repos.kafedra_repo",
          teacher_repo: "repos.teacher_repo",
          validation_contract: "contracts.search.unified_query_contract"
        ]

        ALL_TYPES = %w[disciplines kafedras teachers].freeze

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          q     = request.params[:q]
          types = (request.params[:types] || ALL_TYPES).map(&:to_s) & ALL_TYPES

          payload = {}

          if types.include?("disciplines")
            records = subject_repo.search(q)
            payload[:disciplines] = Admin::Serializers::SubjectSerializer
              .new(records)
              .serializable_hash[:data]
          end

          if types.include?("kafedras")
            records = kafedra_repo.search(q)
            payload[:kafedras] = Admin::Serializers::KafedraSerializer
              .new(records, { include: [:faculty] })
              .serializable_hash[:data]
          end

          if types.include?("teachers")
            records = teacher_repo.search_by_fio(q)
            payload[:teachers] = Admin::Serializers::TeacherSerializer
              .new(records, { include: %i[post academic_degree academic_title] })
              .serializable_hash[:data]
          end

          render_json(response, payload)
        end
      end
    end
  end
end
