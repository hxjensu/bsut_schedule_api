# frozen_string_literal: true

module Admin
  module Serializers
    module Me
      # Callable wrapper for GET /admin/me/kafedras.
      # Registers as container key "serializers.me.kafedras" (filename = "kafedras.rb").
      #
      # Serializes teacher_on_kafedra membership rows for the authenticated teacher.
      # Exposes pochasovoy + the kafedra relationship.
      # Intentionally omits sibling teacher records (privacy: the caller IS the teacher).
      class Kafedras
        def call(memberships)
          Admin::Serializers::Me::KafedrasSerializer
            .new(memberships, { include: [:kafedra] })
            .serializable_hash.to_json
        end
      end
    end
  end
end
