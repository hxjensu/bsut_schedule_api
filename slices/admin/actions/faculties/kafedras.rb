# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      class Kafedras < Admin::Action
        include Deps[
          repo: "repos.kafedra_repo",
          serializer: "serializers.kafedras.index",
          validation_contract: "contracts.faculties.faculty_id_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          kafedras = repo.find_with_faculty(request.params[:faculty_id])
          render_serialized(response, serializer, kafedras)
        end
      end
    end
  end
end
