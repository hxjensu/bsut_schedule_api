# frozen_string_literal: true

module Admin
  module Serializers
    module Me
      # Serializes teacher_on_kafedra membership rows for the /admin/me/kafedras endpoint.
      # Exposes only the data a teacher needs to know about their own department affiliations —
      # deliberately omits sibling teacher data or salary-sensitive fields.
      class KafedrasSerializer < Admin::Serializer
        set_type :me_kafedra

        attributes :pochasovoy

        belongs_to :kafedra, serializer: Admin::Serializers::KafedraSerializer
      end
    end
  end
end
