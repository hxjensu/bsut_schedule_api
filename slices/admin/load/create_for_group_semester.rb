# frozen_string_literal: true

module Admin
  module Load
    class CreateForGroupSemester < Admin::Operation
      include Deps[
        stream_repo:     "repos.curriculum_stream_repo",
        req_repo:        "repos.study_load_requirement_repo",
        assignment_repo: "repos.teaching_assignment_repo",
        room_ref_repo:   "repos.assignment_room_reference_repo"
      ]
      include Dry::Monads[:result]

      STREAM_FIELDS   = %i[subject_id kafedra_id course].freeze
      REQ_FIELDS      = %i[activity_type_id hours_per_event hours_assigned
                           requires_consecutive_pairs split_strategy].freeze
      ROOM_REF_FIELDS = %i[room_id priority_level].freeze

      def call(group_semester_id:, streams:)
        # Collect only the new ids inside the transaction; the repo returns bare
        # structs from :create that have no associations loaded yet.
        created_ids = stream_repo.transaction do
          streams.map do |stream_attrs|
            stream = stream_repo.create(
              group_semester_id: group_semester_id,
              **stream_attrs.slice(*STREAM_FIELDS)
            )

            (stream_attrs[:requirements] || []).each do |req_attrs|
              requirement = req_repo.create(
                stream_id: stream.id,
                **req_attrs.slice(*REQ_FIELDS)
              )

              (req_attrs[:teaching_assignments] || []).each do |assignment_attrs|
                assignment = assignment_repo.create(
                  load_requirement_id:   requirement.id,
                  teacher_on_kafedra_id: assignment_attrs[:teacher_on_kafedra_id]
                )

                (assignment_attrs[:room_references] || []).each do |room_ref_attrs|
                  room_ref_repo.create(
                    teaching_assignment_id: assignment.id,
                    **room_ref_attrs.slice(*ROOM_REF_FIELDS)
                  )
                end
              end
            end

            stream.id
          end
        end

        # Re-read as fully-hydrated aggregates (subject, kafedra, requirements
        # + activity_type) so the serializer has everything it needs.
        stream_repo.created_for_load(created_ids)
      rescue StandardError => e
        Hanami.app["logger"].error("CreateForGroupSemester failed",
                                    exception_class: e.class.name)
        throw_failure(Failure([:load_create_failed, "request could not be processed"]))
      end
    end
  end
end
