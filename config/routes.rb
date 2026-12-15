# frozen_string_literal: true



module APIGeteway
  class Routes < Hanami::Routes
    # Add your routes here. See https://guides.hanamirb.org/routing/overview/ for details.

    get "/readyz", to: "health.show"
    slice :authentication, at: "/auth" do
      post   "/sessions",         to: "sessions.create"   # login
      post   "/sessions/refresh", to: "sessions.refresh"  # rotate access token
      delete "/sessions",         to: "sessions.destroy"  # logout 

      # Account provisioning — super_admin only (enforced in the actions).
      post   "/accounts",     to: "accounts.create"
      get    "/accounts",     to: "accounts.index"
      patch  "/accounts/:id", to: "accounts.update"
      delete "/accounts/:id", to: "accounts.destroy"

      # Self-service password change. Reachable even with must_change_password: true.
      # On success returns a fresh token pair.
      post "/password", to: "passwords.update"
    end

    slice :admin, at: "/admin" do
      # ── Real-time SSE push (auth via a single-use ticket, ?ticket= query param) ─
      post "/stream/ticket", to: "stream.tickets.create"
      get  "/stream",        to: "stream.show"

      # ── Self-service endpoints (teacher / future student) ──────────────────────
      # All /me/* routes are restricted to the calling account's own data.
      # teacher_id is always derived from the JWT — no id param accepted.
      get "/me",          to: "me.show"
      get "/me/semesters", to: "me.semesters"
      get "/me/kafedras", to: "me.kafedras"
      get "/me/load",     to: "me.load"
      get "/me/schedule", to: "me.schedule"
      get    "/me/room_reservations",     to: "me.room_reservations.index"
      post   "/me/room_reservations",     to: "me.room_reservations.create"
      delete "/me/room_reservations/:id", to: "me.room_reservations.destroy"
      get    "/me/schedule_wishes",     to: "me.schedule_wishes.index"
      post   "/me/schedule_wishes",     to: "me.schedule_wishes.create"

      post "/uploads/excel", to: "uploads.create"
      post "/uploads/media", to: "uploads.media"
      get  "/files/:id/url",  to: "uploads.url"

      resources :media_files, only: [:index, :show]
      get "/media_files/:id/url", to: "media_files.url"
      get "/files", to: "uploads.index"
      delete "/files/:id", to: "uploads.destroy"

      resources :semesters, only: [:index, :create, :update, :destroy]

      resources :buildings, only: [:index, :create, :update, :destroy]
      resources :faculties, only: [:index, :create, :update, :destroy]

      get "/faculties/:faculty_id/kafedras",     to: "faculties.kafedras"
      get "/studying_groups", to: "studying_groups.index"
      get "/faculties/:faculty_id/groups",       to: "faculties.groups"
      get "/faculties/:faculty_id/schedule",     to: "faculties.schedule"
      # Date-resolved aggregate timetable. Keep the legacy semester grid above
      # untouched for existing API consumers.
      get "/faculties/:faculty_id/schedule/occurrences", to: "faculties.schedule_occurrences"
      get "/faculties/:faculty_id/teachers",     to: "faculties.teachers"
      get "/faculties/:faculty_id/load",         to: "faculties.load"
      get "/faculties/:faculty_id/specialities", to: "faculties.specialities"

      get "/kafedras/:kafedra_id/teachers",          to: "kafedras.teachers"
      get "/kafedras/:kafedra_id/curriculum_streams", to: "kafedras.curriculum_streams"
      get "/kafedras/:kafedra_id/load",              to: "kafedras.load"
      get "/kafedras/:kafedra_id/schedule",          to: "kafedras.schedule"
      # Date-resolved aggregate timetable; see the faculty sibling above.
      get "/kafedras/:kafedra_id/schedule/occurrences", to: "kafedras.schedule_occurrences"
      # University-wide date-resolved timetable. This is a separate read surface;
      # the existing faculty, department and semester-grid contracts stay intact.
      get "/schedule/occurrences", to: "schedules.university_occurrences"
      get "/schedule/grid", to: "schedules.university_grid"
      get "/schedule/group_roster", to: "schedule.group_roster"
      post "/kafedras/:kafedra_id/notices/print_batch", to: "kafedras.notice_print_batch"
      resources :kafedras, only: [:index, :create, :update, :destroy]
      get "/student_groups/admission_years", to: "student_groups.admission_years"
      resources :student_groups, only: [:index, :show, :create, :update, :destroy]

      get    "/student_groups/:id/semesters",          to: "student_groups.semesters"
      post   "/student_groups/:id/semesters",          to: "student_groups.add_semester"
      post   "/student_groups/:id/generate_semesters", to: "student_groups.generate_semesters"
      patch  "/student_group_semesters/:id",           to: "student_group_semesters.update"
      delete "/student_group_semesters/:id",           to: "student_group_semesters.destroy"

      post   "/student_group_semesters/:id/load",              to: "student_group_semesters.load"
      get    "/student_group_semesters/:id/load",              to: "student_group_semesters.load_view"
      delete "/student_group_semesters/:id/load",              to: "student_group_semesters.load_destroy"
      get    "/student_group_semesters/:id/curriculum_streams", to: "student_group_semesters.curriculum_streams"
      get    "/student_group_semesters/:id/schedule",           to: "student_group_semesters.schedule"
      get    "/student_group_semesters/:id/schedule/occurrences", to: "student_group_semesters.schedule_occurrences"

      get   "/student_group_semesters/:id/periods", to: "student_group_semesters.periods_index"
      post  "/student_group_semesters/:id/periods", to: "student_group_semesters.periods"
      patch "/student_group_semesters/:id/periods", to: "student_group_semesters.periods"
      # Periods had create/upsert but no delete, so a period added by mistake was
      # permanent — and a stray dated period replaces the ordinary schedule for
      # the dates it covers.
      delete "/student_group_semester_periods/:id", to: "student_group_semester_periods.destroy"

      resources :subjects, only: [:index, :create, :update, :destroy]

      get "/teachers/:teacher_id/load",     to: "teachers.load"
      get "/teachers/:teacher_id/schedule", to: "teachers.schedule"
      get "/teachers/:teacher_id/notice",   to: "teachers.notice"
      get "/teachers/:teacher_id/notices/print", to: "teachers.notice_print"
      get "/teachers/:teacher_id/kafedras", to: "teachers.kafedras"
      resources :teachers, only: [:index, :show, :create, :update, :destroy]

      # One polling endpoint serves both single-teacher and department export jobs.
      get "/notices/print_batch/:job_id", to: "notice_exports.show"
      
      resources :teacher_on_kafedras, only: [:index, :create, :update, :destroy]
      resources :teaching_assignments, only: [:index, :show, :create, :update, :destroy]

      resources :time_slots, only: [:index, :create, :update, :destroy]
      resources :week_types, only: [:index, :create, :update, :destroy]

      resources :study_load_requirements, only: [:index, :create, :update, :destroy]
      put "/study_load_requirements/:id/assignments", to: "study_load_requirements.replace_assignments"

      resources :room_types, only: [:index, :create, :update, :destroy]
      resources :activity_types, only: [:index, :create, :update, :destroy]
      get "/activity_type_period_rules", to: "activity_type_period_rules.index"
      put "/activity_type_period_rules", to: "activity_type_period_rules.replace"
      resources :building_types, only: [:index, :create, :update, :destroy]
      resources :rooms, only: [:index, :create, :update, :destroy]
      get "/rooms/:room_id/schedule",  to: "rooms.schedule"
      # Room occupancy moved here from the public portal: with ?date= a single day,
      # otherwise the current + next week window, with room_reservations overlaid.
      get "/rooms/:room_id/occupancy", to: "rooms.occupancy"
      resources :aviability_types, only: [:index, :create, :update, :destroy]
      resources :room_avialabilities, only: [:index, :create, :update, :destroy]
      resources :posts, only: [:index, :create, :update, :destroy]
      resources :academic_titles, only: [:index, :create, :update, :destroy]
      resources :academic_degrees, only: [:index, :create, :update, :destroy]
      resources :curriculum_streams, only: [:index, :create, :update, :destroy]

      resources :event_teachers, only: [:create, :update, :destroy]

      # Additional rooms for one event. The PRIMARY room stays on
      # schedule_events.room_id; these are the extra ones.
      get    "/event_rooms",     to: "event_rooms.index"
      post   "/event_rooms",     to: "event_rooms.create"
      delete "/event_rooms/:id", to: "event_rooms.destroy"

      post "/schedule_events/planner", to: "schedule_events.planner"
      resources :schedule_events, only: [:index, :create, :update, :destroy]
      post "/schedule_events/from_recommendation", to: "schedule_events.from_recommendation"

      post "/schedule_events/:id/swap",      to: "schedule_events.swap"
      post "/schedule_events/:id/transfers", to: "schedule_events.transfers"
      post "/event_transfers/batch",         to: "event_transfers.batch_create"
      get  "/schedule_events/:id/transfers", to: "schedule_events.transfers_index"
      get  "/schedule_events/:id/assignment_candidates", to: "schedule_events.assignment_candidates"
      get  "/schedule_events/:id/batch",      to: "schedule_events.batch"
      delete "/event_transfers/:id",         to: "event_transfers.destroy"

      post "/schedule_recommendations", to: "schedule_recommendations.create"

      # Schedule load overview (enriched with actual_hours / control_sum)
      get  "/schedule/load",        to: "schedule.load_overview"
      get  "/schedule/load/stream", to: "schedule.load_stream"

      # Alias routes — API consumers use these URIs (backward-compat originals kept above)
      get "/schedule/load_overview", to: "schedule.load_overview"
      get "/schedule/load_stream",   to: "schedule.load_stream"
      get "/schedule/analysis",      to: "schedule.analysis"
      get "/schedule/teacher_wishes", to: "schedule.teacher_wishes.index"
      post "/schedule/teacher_wishes", to: "schedule.teacher_wishes.create"
      patch "/schedule/teacher_wishes/:id", to: "schedule.teacher_wishes.update"
      post "/schedule/generation_runs",     to: "schedule.generation_runs_create"
      post "/internal/schedule_generation_runs/:id/progress", to: "schedule.generation_runs_progress"
      get  "/schedule/generation_runs/:id",  to: "schedule.generation_runs_show"
      get  "/schedule/generation_runs/:id/progress", to: "schedule.generation_runs_progress_show"
      post "/schedule/generation_runs/:id/cancel", to: "schedule.generation_runs_cancel"
      post "/schedule/generation_runs/:id/publish", to: "schedule.generation_runs_publish"
      patch "/schedule/generation_runs/:id/proposal/:proposal_key", to: "schedule.generation_runs_edit_proposal"
      patch "/schedule/generation_runs/:id/unplaced/:requirement_key/:ordinal/:subgroup", to: "schedule.generation_runs_place_unplaced"
      patch "/schedule/generation_runs/:id/existing_events/:event_id", to: "schedule.generation_runs_stage_existing_edit"
      patch "/schedule/generation_runs/:id/dated_events/:event_id", to: "schedule.generation_runs_stage_dated_event_edit"

      resources :teacher_time_constraints, only: [:index, :create, :destroy]

      resources :specialities, only: [:index, :create, :update, :destroy]
      get "/specialities/:speciality_id/student_groups", to: "specialities.student_groups"

      resources :assignment_room_references, only: [:index, :create, :update, :destroy]

      # Full-text search (pg_trgm) — unified + per-entity
      get "/search",             to: "search.unified"
      get "/search/disciplines", to: "search.disciplines"
      get "/search/kafedras",    to: "search.kafedras"
      get "/search/teachers",    to: "search.teachers"
      get "/search/rooms",       to: "search.rooms"

      resources :audit_logs, only: [:index, :show]

      resources :room_reservations, only: [:index, :create, :update, :destroy]
      resources :holidays, only: [:index, :create, :update, :destroy]
      resources :weekday_transfers, only: [:index, :create, :destroy]

      # Week parity as the server computes it — the admin UI reads the rule from here
      # instead of reimplementing it client-side.
      get "/calendar/week_parity", to: "calendar.week_parity"
      put "/calendar/week_parity", to: "calendar.update_week_parity"

      # Materialized view reads + refresh
      get  "/views/teaching_load",       to: "views.teaching_load"
      get  "/views/teacher_constraints", to: "views.teacher_constraints"
      get  "/views/room_reservations",   to: "views.room_reservations"
      post "/views/refresh",             to: "views.refresh"

    end

    # Public portal. Schedule endpoints are date-resolved: the server holds Moscow
    # date/time and matches it against each group's own configured semester window
    # (student_group_semester_periods, period_kind = 'semester'). Callers no longer
    # pass semester_id; an optional ?date=YYYY-MM-DD overrides "today".
    slice :portal, at: "/public" do
      get "/faculties",                           to: "faculties.index"
      # Deprecated: semester selection is now resolved server-side from the date.
      get "/semesters",                           to: "semesters.index"
      get "/kafedras",                            to: "kafedras.index"
      get "/kafedras/:kafedra_id/teachers",       to: "kafedras.teachers"
      get "/kafedras/:kafedra_id/schedule",       to: "kafedras.schedule"
      get "/faculties/:faculty_id/groups",        to: "faculties.groups"
      get "/teachers",                            to: "teachers.index"
      get "/teachers/:teacher_id/schedule",       to: "teachers.schedule"
      get "/rooms",                               to: "rooms.index"
      get "/schedule/rooms",                      to: "rooms.occupancy"
      # Room occupancy and room schedule moved to /admin — they are operations
      # concerns, not public information. The rooms index stays for public pickers.
      get "/groups/:group_semester_id/now",       to: "groups.now"
      get "/groups/:group_semester_id/schedule",  to: "groups.schedule"
      get "/groups/:group_semester_id/periods",   to: "groups.periods"
    end

    slice :map, at: "/map" do
      get "/buildings", to: "map_buildings.index"
      get "/rooms", to: "map_rooms.index"
      get "/floors", to: "floors.index"
      get "/search/rooms", to: "map_rooms.search"
      get "/vertical_transitions", to: "vertical_transitions.index"
      get "/virtual_layers", to: "virtual_layers.index"
      get "/floor_edge_collections", to: "floor_edge_collections.index"
      get "/vertices", to: "vertices.index"
      get "/edges", to: "edges.index"
      get "/routes/room_to_room", to: "routes.room_to_room"
      get "/map_room_graph_links", to: "map_room_graph_links.index"
    end
  end
end
