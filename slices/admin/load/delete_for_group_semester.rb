# frozen_string_literal: true

module Admin
  module Load
    # Removes the entire load distribution for a group-semester and returns the
    # hydrated stream list as it existed before deletion.
    #
    # The repo method takes a pre-deletion snapshot so the serializer always
    # receives a valid collection, even though the rows are gone by the time the
    # action renders the response.
    class DeleteForGroupSemester < Admin::Operation
      include Deps[stream_repo: "repos.curriculum_stream_repo"]
      include Dry::Monads[:result]

      def call(group_semester_id:)
        stream_repo.delete_for_group_semester(group_semester_id)
      rescue StandardError => e
        Hanami.app["logger"].error("DeleteForGroupSemester failed",
                                    exception_class: e.class.name)
        throw_failure(Failure([:load_delete_failed, "request could not be processed"]))
      end
    end
  end
end
