# frozen_string_literal: true

module Admin
  module Actions
    module Concerns
      # Collapses the standard CRUD body to a single call. Any action injecting
      # +repo+, +validation_contract+ and +presenter+ can express itself in one line;
      # the (resource, action) authorization descriptor, audit snapshot and HATEOAS
      # presentation are all inherited unchanged from Admin::Action.
      module Resourceful
        def create_resource(request, response, key, status: 201)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = repo.create_with_associations(request.params[key])
          present(request, response, presenter, record, status: status)
        end

        def update_resource(request, response, key)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = repo.update_with_associations(request.params[:id], request.params[key])
          return render_json(response, { error: "#{key.to_s.tr('_', ' ').capitalize} not found" }, status: 404) unless record

          present(request, response, presenter, record)
        end
      end
    end
  end
end
