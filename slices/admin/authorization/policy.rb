# auto_register: false
# frozen_string_literal: true

module Admin
  module Authorization
    # Declarative capability policy.
    #
    # Reads are role and scope checked in Authorizer. Public catalogs are readable by
    # authenticated staff, while faculty/kafedra-owned records require the matching scope.
    # Scheduler is university-wide for planning reads. Self-service accounts are restricted
    # to their own explicitly whitelisted resources.
    #
    # Writes are tiered by action (create / update / delete):
    #
    #   :global   reference data — super_admin or explicit references.manage grant
    #   :faculty  faculty-structure or load creation/deletion — super_admin + faculty_admin (in-scope)
    #   :kafedra  in-kafedra edits — + kafedra_admin (in-scope)  [but NOT create/delete load]
    #   :schedule timetable data — + scheduler (globally) + scoped admins
    #
    # WRITE_MATRIX is a nested frozen Hash:
    #   { resource_string => { action_symbol => tier_symbol, … }, … }
    #
    # Any resource or action not present in the matrix defaults to :global (default-deny),
    # so newly added domain entities are locked down until a conscious policy decision.
    module Policy
      GLOBAL   = :global
      FACULTY  = :faculty
      KAFEDRA  = :kafedra
      SCHEDULE = :schedule

      # ---------------------------------------------------------------------------
      # Per-resource, per-action tier matrix.
      # ---------------------------------------------------------------------------
      WRITE_MATRIX = {
        # ── Kafedra/Faculty structure ────────────────────────────────────────────
        # Only faculty_admin (+ super_admin) may restructure the organisation.
        "kafedras"                => { create: FACULTY, update: FACULTY, delete: FACULTY },
        "specialities"            => { create: FACULTY, update: FACULTY, delete: FACULTY },
        "student_groups"          => { create: FACULTY, update: FACULTY, delete: FACULTY },
        "student_group_semesters" => { create: FACULTY, update: FACULTY, delete: FACULTY },

        # ── Teacher management ───────────────────────────────────────────────────
        # A kafedra administrator may create a teacher only inside their own kafedra.
        # ScopeResolver checks every submitted kafedra assignment independently.
        "teachers"               => { create: KAFEDRA, update: KAFEDRA, delete: FACULTY },

        # A kafedra_admin may add a newly created teacher to their own kafedra. Removing
        # memberships remains a faculty-level decision.
        "teacher_on_kafedras"    => { create: KAFEDRA, update: KAFEDRA, delete: FACULTY },

        # ── Teaching-load domain ─────────────────────────────────────────────────
        # Load is owned by kafedra, even when its selected student groups belong to another
        # faculty. The admin may manage the kafedra's load rows, while group records remain
        # read-only and faculty membership remains outside this permission.
        "curriculum_streams"       => { create: KAFEDRA, update: KAFEDRA, delete: KAFEDRA },
        "study_load_requirements"  => { create: KAFEDRA, update: KAFEDRA, delete: KAFEDRA },
        "teaching_assignments"     => { create: KAFEDRA, update: KAFEDRA, delete: KAFEDRA },

        # Room references and teacher constraints are operational: kafedra_admin handles all.
        "assignment_room_references" => { create: KAFEDRA, update: KAFEDRA, delete: KAFEDRA },
        "teacher_time_constraints"   => { create: KAFEDRA, update: KAFEDRA, delete: KAFEDRA },

        # ── Schedule / timetable ─────────────────────────────────────────────────
        "schedule_events"         => { create: SCHEDULE, update: SCHEDULE, delete: SCHEDULE },
        "event_teachers"          => { create: SCHEDULE, update: SCHEDULE, delete: SCHEDULE },
        "schedule_recommendations" => { create: SCHEDULE, update: SCHEDULE, delete: SCHEDULE },
        "schedule_generation_runs" => { create: SCHEDULE, update: SCHEDULE },
        "teacher_schedule_wishes" => { create: SCHEDULE, update: SCHEDULE },
        # Generation creates a private persisted job and exposes schedule-derived
        # data, so it has the same scoped operational tier as timetable writes.
        "notice_exports"          => { create: SCHEDULE },

        # ── Calendar & reservations ──────────────────────────────────────────────
        # Operational, day-to-day scheduling data — scheduler (globally) or a
        # scoped admin for their own faculty/kafedra, same tier as schedule_events.
        "room_reservations"       => { create: SCHEDULE, update: SCHEDULE, delete: SCHEDULE },
        "weekday_transfers"       => { create: SCHEDULE, delete: SCHEDULE },
        "event_transfers"         => { create: SCHEDULE, delete: SCHEDULE },
        "activity_type_period_rules" => { update: GLOBAL },
        "week_parity_calendar" => { update: GLOBAL },

        # University-wide "red days" — affects every faculty/kafedra at once, so this
        # stays at the secure default (GLOBAL / super_admin only). Listed explicitly
        # so the omission from this matrix can't be mistaken for an oversight.
        "holidays"                => { create: GLOBAL, update: GLOBAL, delete: GLOBAL },

        # ── Uploads ───────────────────────────────────────────────────────────────
        # Excel ingestion rewrites global curriculum/load structure — super_admin only,
        # listed explicitly for the same reason as "holidays" above.
        "uploads_excel"           => { create: GLOBAL },
        # Media (images/documents) has no faculty/kafedra owner of its own — any
        # admin-tier role may attach one, same as a freshly created teacher row
        # (see Authorizer#creatable_without_owner?).
        "uploads_media"           => { create: KAFEDRA },

        # Per-group academic calendar windows — structural curriculum data, same tier
        # as the student_group_semesters row it hangs off.
        "student_group_semester_periods" => { create: FACULTY, update: FACULTY, delete: FACULTY },

        # Bulk load-distribution create/destroy for a whole group-semester
        # (POST/DELETE .../student_group_semesters/:id/load). Deliberately a distinct
        # resource from "curriculum_streams": the payload spans many streams that may
        # belong to different kafedras, so ScopeResolver's single-owner chain doesn't
        # apply — each action does its own all-or-nothing kafedra_admin scope check
        # in-handler instead. KAFEDRA (not FACULTY) so kafedra_admin reaches that check
        # at all; ownerless-creatable (see Authorizer::OWNERLESS_CREATABLE) so the base
        # gate doesn't try to resolve owners against a mismatched id.
        "student_group_semester_load"    => { create: KAFEDRA, delete: KAFEDRA }
      }.freeze

      module_function

      # Returns the required tier for the given (resource, action) pair.
      # Falls back to GLOBAL for anything not explicitly listed (secure default).
      def tier_for(resource, action)
        WRITE_MATRIX.dig(resource.to_s, action.to_sym) || GLOBAL
      end
    end
  end
end
