--
-- PostgreSQL database dump
--



SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: btree_gist; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;


--
-- Name: EXTENSION btree_gist; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION btree_gist IS 'support for indexing common datatypes in GiST';


--
-- Name: pg_trgm; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA public;


--
-- Name: EXTENSION pg_trgm; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pg_trgm IS 'text similarity measurement and index searching based on trigrams';


--
-- Name: pgcrypto; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;


--
-- Name: EXTENSION pgcrypto; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pgcrypto IS 'cryptographic functions';


--
-- Name: postgis; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA public;


--
-- Name: EXTENSION postgis; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION postgis IS 'PostGIS geometry and geography spatial types and functions';


--
-- Name: pgrouting; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgrouting WITH SCHEMA public;


--
-- Name: EXTENSION pgrouting; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pgrouting IS 'pgRouting Extension';


--
-- Name: floor_id_for_level(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.floor_id_for_level(p_level integer) RETURNS bigint
    LANGUAGE sql STABLE
    AS $$
  SELECT id FROM floors 
  WHERE level = p_level 
  LIMIT 1;
$$;


--
-- Name: lock_teacher_preference_context(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.lock_teacher_preference_context() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(1835625579, 1);
  PERFORM pg_advisory_xact_lock(1835625582, 1);
  RETURN NULL;
END;
$$;


--
-- Name: nearest_vertex(integer, public.geometry); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.nearest_vertex(p_floor_level integer, p_geom public.geometry) RETURNS bigint
    LANGUAGE sql STABLE
    AS $$
  SELECT v.id FROM vertices v
  JOIN floors f ON f.id = v.floor_id
  WHERE f.level = p_floor_level
  ORDER BY v.geom_2d <-> CASE
    WHEN ST_SRID(p_geom) = 3857 THEN ST_Force2D(p_geom)::geometry(Point, 3857)
    WHEN ST_SRID(p_geom) = 4326 THEN ST_Transform(ST_Force2D(p_geom), 3857)::geometry(Point, 3857)
    ELSE ST_Transform(ST_SetSRID(ST_Force2D(p_geom), 4326), 3857)::geometry(Point, 3857)
  END
  LIMIT 1;
$$;


--
-- Name: notify_mv_refresh(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_mv_refresh() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF NEW.status = 'processed' AND (OLD.status IS NULL OR OLD.status <> 'processed') THEN
    PERFORM pg_notify('mv_refresh', NEW.id::text);
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: reject_audit_log_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reject_audit_log_mutation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  RAISE EXCEPTION 'audit_logs are append-only';
END;
$$;


--
-- Name: shortest_path(bigint, bigint, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.shortest_path(p_from_vertex bigint, p_to_vertex bigint, p_directed boolean DEFAULT false) RETURNS TABLE(seq integer, path_seq integer, node bigint, edge bigint, cost double precision, agg_cost double precision, floor_from_level integer, floor_to_level integer, geom_4326 public.geometry)
    LANGUAGE plpgsql STABLE
    AS $$
DECLARE
  v_start_geom geometry;
  v_end_geom geometry;
BEGIN
  SELECT geom_2d INTO v_start_geom FROM vertices WHERE id = p_from_vertex;
  SELECT geom_2d INTO v_end_geom FROM vertices WHERE id = p_to_vertex;

  IF v_start_geom IS NULL OR v_end_geom IS NULL THEN
    RAISE EXCEPTION 'Start or End vertex not found';
  END IF;

  RETURN QUERY
  WITH route AS (
    SELECT * FROM pgr_dijkstra(
      format('SELECT id, source, target, weight AS cost, reverse_weight AS reverse_cost 
              FROM edges 
              WHERE geom_2d && ST_Expand(ST_MakeBox2D(%L::geometry, %L::geometry), 200)', 
              v_start_geom, v_end_geom),
      p_from_vertex, p_to_vertex, p_directed
    )
  )
  SELECT
    route.seq::integer, route.path_seq::integer, route.node, route.edge, route.cost, route.agg_cost,
    ff.level AS floor_from_level, ft.level AS floor_to_level, e.geom_4326
  FROM route
  LEFT JOIN edges e ON e.id = route.edge
  LEFT JOIN floors ff ON ff.id = e.floor_from_id
  LEFT JOIN floors ft ON ft.id = e.floor_to_id
  ORDER BY route.seq;
END;
$$;


--
-- Name: validate_account_permission_grant_scope(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_account_permission_grant_scope() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF NEW.scope_type = 'faculty' AND NOT EXISTS (SELECT 1 FROM faculties WHERE id = NEW.scope_id) THEN
    RAISE EXCEPTION 'permission grant references missing faculty %', NEW.scope_id;
  END IF;
  IF NEW.scope_type = 'kafedra' AND NOT EXISTS (SELECT 1 FROM kafedras WHERE id = NEW.scope_id) THEN
    RAISE EXCEPTION 'permission grant references missing kafedra %', NEW.scope_id;
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: vertex_for_map_room(bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.vertex_for_map_room(p_map_room_id bigint) RETURNS bigint
    LANGUAGE sql STABLE
    AS $$
  SELECT vertex_id FROM map_room_graph_links
  WHERE map_room_id = p_map_room_id
  LIMIT 1;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: academic_degrees; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.academic_degrees (
    id integer NOT NULL,
    name character varying(50) NOT NULL,
    short_name character varying(50) NOT NULL
);


--
-- Name: academic_degrees_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.academic_degrees ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.academic_degrees_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: academic_titles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.academic_titles (
    id integer NOT NULL,
    name character varying(50) NOT NULL,
    short_name character varying(50) NOT NULL
);


--
-- Name: academic_titles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.academic_titles ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.academic_titles_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: account_permission_grants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.account_permission_grants (
    id integer NOT NULL,
    account_id uuid NOT NULL,
    permission text NOT NULL,
    scope_type text NOT NULL,
    scope_id integer DEFAULT 0 NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT account_permission_grants_scope_check CHECK ((((permission = 'references.manage'::text) AND (scope_type = 'university'::text) AND (scope_id = 0)) OR ((permission = 'schedule.publish'::text) AND (((scope_type = 'university'::text) AND (scope_id = 0)) OR ((scope_type = ANY (ARRAY['faculty'::text, 'kafedra'::text])) AND (scope_id > 0))))))
);


--
-- Name: account_permission_grants_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.account_permission_grants ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.account_permission_grants_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: account_scopes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.account_scopes (
    id integer NOT NULL,
    account_id uuid NOT NULL,
    faculty_id integer,
    kafedra_id integer,
    CONSTRAINT account_scopes_exactly_one_target CHECK (((((faculty_id IS NOT NULL))::integer + ((kafedra_id IS NOT NULL))::integer) = 1))
);


--
-- Name: account_scopes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.account_scopes ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.account_scopes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: accounts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.accounts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    email text NOT NULL,
    password_digest text NOT NULL,
    role text NOT NULL,
    status text DEFAULT 'active'::text NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    teacher_id integer,
    must_change_password boolean DEFAULT false NOT NULL,
    roles text[] DEFAULT ARRAY[]::text[] NOT NULL,
    session_version bigint DEFAULT 1 NOT NULL,
    CONSTRAINT accounts_role_check CHECK ((role = ANY (ARRAY['super_admin'::text, 'faculty_admin'::text, 'kafedra_admin'::text, 'scheduler'::text, 'teacher'::text, 'student'::text]))),
    CONSTRAINT accounts_roles_check CHECK ((((cardinality(roles) >= 1) AND (cardinality(roles) <= 6)) AND (roles[1] = role) AND (roles <@ ARRAY['super_admin'::text, 'faculty_admin'::text, 'kafedra_admin'::text, 'scheduler'::text, 'teacher'::text, 'student'::text]))),
    CONSTRAINT accounts_session_version_positive CHECK ((session_version > 0)),
    CONSTRAINT accounts_status_check CHECK ((status = ANY (ARRAY['active'::text, 'disabled'::text])))
);


--
-- Name: activity_type_period_rules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activity_type_period_rules (
    id integer NOT NULL,
    activity_type_id integer NOT NULL,
    period_kind character varying(30) NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT activity_type_period_rules_period_kind_check CHECK (((period_kind)::text = ANY ((ARRAY['lecture_week'::character varying, 'credit_week'::character varying, 'exam_session'::character varying])::text[])))
);


--
-- Name: activity_type_period_rules_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.activity_type_period_rules ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.activity_type_period_rules_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: activity_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activity_types (
    id integer NOT NULL,
    name character varying(30) NOT NULL,
    short_name character varying(10)
);


--
-- Name: activity_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.activity_types ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.activity_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: assignment_room_references; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.assignment_room_references (
    id integer NOT NULL,
    teaching_assignment_id integer NOT NULL,
    room_id integer NOT NULL,
    priority_level integer DEFAULT 3 NOT NULL
);


--
-- Name: assignment_room_references_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.assignment_room_references ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.assignment_room_references_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_logs (
    id integer NOT NULL,
    user_id uuid,
    action text NOT NULL,
    entity_type text NOT NULL,
    entity_id integer,
    before_data jsonb,
    after_data jsonb,
    ip_address inet,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: audit_logs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.audit_logs ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.audit_logs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: aviability_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.aviability_types (
    id integer NOT NULL,
    name character varying(30) NOT NULL
);


--
-- Name: aviability_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.aviability_types ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.aviability_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: building_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.building_types (
    id integer NOT NULL,
    name character varying(30) NOT NULL,
    short_name character varying(30) NOT NULL
);


--
-- Name: building_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.building_types ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.building_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: buildings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buildings (
    id integer NOT NULL,
    building_type_id integer NOT NULL,
    number integer,
    external_code text
);


--
-- Name: buildings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.buildings ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.buildings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: curriculum_streams; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.curriculum_streams (
    id integer NOT NULL,
    subject_id integer NOT NULL,
    kafedra_id integer NOT NULL,
    course integer,
    group_semester_id integer NOT NULL
);


--
-- Name: curriculum_streams_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.curriculum_streams ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.curriculum_streams_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: edges; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.edges (
    id bigint NOT NULL,
    source integer,
    target integer,
    floor_from_id integer,
    floor_to_id integer,
    edge_type text,
    group_id integer,
    weight double precision,
    reverse_weight double precision,
    properties jsonb DEFAULT '{}'::jsonb,
    geom public.geometry(LineStringZ,3857),
    geom_2d public.geometry(LineString,3857) GENERATED ALWAYS AS ((public.st_force2d(geom))::public.geometry(LineString,3857)) STORED,
    geom_4326 public.geometry(LineString,4326) GENERATED ALWAYS AS ((public.st_transform(public.st_force2d(geom), 4326))::public.geometry(LineString,4326)) STORED
);


--
-- Name: edges_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.edges ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.edges_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: event_consumptions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.event_consumptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    consumer text NOT NULL,
    event_id text NOT NULL,
    processed_at timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: event_outbox; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.event_outbox (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    channel text NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    last_error text,
    available_at timestamp without time zone DEFAULT now() NOT NULL,
    locked_at timestamp without time zone,
    locked_by text,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    published_at timestamp without time zone,
    CONSTRAINT status_check CHECK ((status = ANY (ARRAY['pending'::text, 'published'::text, 'failed'::text])))
);


--
-- Name: event_rooms; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.event_rooms (
    id integer NOT NULL,
    event_id integer NOT NULL,
    room_id integer NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: event_rooms_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.event_rooms ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.event_rooms_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: event_teachers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.event_teachers (
    id integer NOT NULL,
    event_id integer NOT NULL,
    teacher_on_kafedra_id integer NOT NULL
);


--
-- Name: event_teachers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.event_teachers ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.event_teachers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: event_transfers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.event_transfers (
    id integer NOT NULL,
    schedule_event_id integer NOT NULL,
    new_time_slot_id integer,
    new_room_id integer,
    created_by_id uuid NOT NULL,
    original_date date NOT NULL,
    transfer_type text NOT NULL,
    new_date date,
    reason text,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    new_subgroup_number integer,
    cancelled_at_destination boolean DEFAULT false NOT NULL,
    new_teacher_on_kafedra_ids jsonb,
    new_room_ids jsonb,
    assignment_history jsonb DEFAULT '[]'::jsonb NOT NULL,
    CONSTRAINT event_transfers_assignment_history_check CHECK ((jsonb_typeof(assignment_history) = 'array'::text)),
    CONSTRAINT event_transfers_assignment_overrides_require_move_check CHECK (((transfer_type = 'moved'::text) OR ((new_teacher_on_kafedra_ids IS NULL) AND (new_room_ids IS NULL)))),
    CONSTRAINT event_transfers_cancelled_destination_check CHECK (((NOT cancelled_at_destination) OR (transfer_type = 'moved'::text))),
    CONSTRAINT event_transfers_check CHECK ((((transfer_type = 'cancelled'::text) AND (new_date IS NULL) AND (new_time_slot_id IS NULL)) OR ((transfer_type = 'moved'::text) AND (new_date IS NOT NULL)))),
    CONSTRAINT event_transfers_new_subgroup_number_check CHECK (((new_subgroup_number IS NULL) OR ((new_subgroup_number >= 0) AND (new_subgroup_number <= 2)))),
    CONSTRAINT event_transfers_room_overrides_check CHECK (((new_room_ids IS NULL) OR
CASE
    WHEN (jsonb_typeof(new_room_ids) = 'array'::text) THEN ((jsonb_array_length(new_room_ids) >= 0) AND (jsonb_array_length(new_room_ids) <= 2))
    ELSE false
END)),
    CONSTRAINT event_transfers_subgroup_requires_move_check CHECK (((transfer_type = 'moved'::text) OR (new_subgroup_number IS NULL))),
    CONSTRAINT event_transfers_teacher_overrides_check CHECK (((new_teacher_on_kafedra_ids IS NULL) OR
CASE
    WHEN (jsonb_typeof(new_teacher_on_kafedra_ids) = 'array'::text) THEN ((jsonb_array_length(new_teacher_on_kafedra_ids) >= 0) AND (jsonb_array_length(new_teacher_on_kafedra_ids) <= 2))
    ELSE false
END)),
    CONSTRAINT event_transfers_type_check CHECK ((transfer_type = ANY (ARRAY['moved'::text, 'cancelled'::text])))
);


--
-- Name: event_transfers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.event_transfers ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.event_transfers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: excel_files; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_files (
    id integer NOT NULL,
    title text NOT NULL,
    storage_id text NOT NULL,
    status text DEFAULT 'uploaded'::text NOT NULL,
    metadata jsonb,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    semester_id integer,
    uploaded_by_account_id uuid,
    original_filename text DEFAULT ''::text NOT NULL
);


--
-- Name: excel_files_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.excel_files ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.excel_files_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: excel_processor_imported_load_state; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_imported_load_state (
    requirement_id integer NOT NULL,
    last_imported_hours integer NOT NULL
);


--
-- Name: excel_processor_imported_reference_field_state; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_imported_reference_field_state (
    entity_type text NOT NULL,
    entity_id integer NOT NULL,
    field_name text NOT NULL,
    last_imported_value jsonb NOT NULL
);


--
-- Name: excel_processor_imported_room_availability_state; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_imported_room_availability_state (
    availability_id integer NOT NULL,
    last_imported_number integer NOT NULL
);


--
-- Name: excel_processor_legacy_entities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_legacy_entities (
    entity_type text NOT NULL,
    external_code text NOT NULL,
    entity_id integer NOT NULL
);


--
-- Name: excel_processor_legacy_student_groups; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_legacy_student_groups (
    legacy_id text NOT NULL,
    group_id integer,
    source_file_id bigint,
    speciality_code text,
    admission_year integer,
    source_data jsonb NOT NULL,
    source_row_number integer
);


--
-- Name: excel_processor_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_migrations (
    name text NOT NULL,
    applied_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: excel_processor_pending_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_pending_assignments (
    fingerprint text NOT NULL,
    semester_id integer NOT NULL,
    source_file_id bigint,
    row_position integer NOT NULL,
    group_name text,
    reason text NOT NULL,
    detail text,
    source_data jsonb NOT NULL
);


--
-- Name: excel_processor_pending_room_equipment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_pending_room_equipment (
    fingerprint text NOT NULL,
    source_file_id bigint,
    room_code text,
    equipment_code text,
    reason text NOT NULL,
    source_data jsonb NOT NULL,
    source_row_number integer
);


--
-- Name: excel_processor_schemas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_schemas (
    id bigint NOT NULL,
    code text NOT NULL,
    schema jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: excel_processor_schemas_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.excel_processor_schemas_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: excel_processor_schemas_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.excel_processor_schemas_id_seq OWNED BY public.excel_processor_schemas.id;


--
-- Name: excel_processor_source_blobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_source_blobs (
    content_sha256 text NOT NULL,
    content bytea NOT NULL,
    size_bytes bigint NOT NULL,
    archived_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: excel_processor_source_rows; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_source_rows (
    file_id bigint NOT NULL,
    sheet_index integer NOT NULL,
    sheet_name text NOT NULL,
    row_number integer NOT NULL,
    cells jsonb NOT NULL
);


--
-- Name: excel_processor_source_workbooks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.excel_processor_source_workbooks (
    file_id bigint NOT NULL,
    structure_code text NOT NULL,
    content_sha256 text NOT NULL,
    sheet_count integer NOT NULL,
    archived_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: faculties; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.faculties (
    id integer NOT NULL,
    name character varying(255) NOT NULL,
    short_name character varying(25) NOT NULL
);


--
-- Name: faculties_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.faculties ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.faculties_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: floor_edge_collections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.floor_edge_collections (
    id bigint NOT NULL,
    floor_id integer,
    source_fid bigint,
    properties jsonb DEFAULT '{}'::jsonb,
    geom public.geometry(MultiLineString,3857),
    geom_4326 public.geometry(MultiLineString,4326) GENERATED ALWAYS AS ((public.st_transform(geom, 4326))::public.geometry(MultiLineString,4326)) STORED
);


--
-- Name: floor_edge_collections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.floor_edge_collections ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.floor_edge_collections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: floors; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.floors (
    id bigint NOT NULL,
    level integer,
    name text,
    elevation_m numeric(10,3) DEFAULT 0
);


--
-- Name: floors_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.floors ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.floors_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: holidays; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.holidays (
    id integer NOT NULL,
    created_by_id uuid NOT NULL,
    holiday_date date NOT NULL,
    name text NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    makeup_date date,
    CONSTRAINT holidays_makeup_date_differs_check CHECK (((makeup_date IS NULL) OR (makeup_date <> holiday_date)))
);


--
-- Name: holidays_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.holidays ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.holidays_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: kafedras; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.kafedras (
    id integer NOT NULL,
    faculty_id integer NOT NULL,
    name character varying(255) NOT NULL,
    short_name character varying(20) NOT NULL
);


--
-- Name: kafedras_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.kafedras ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.kafedras_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: map_buildings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.map_buildings (
    id integer NOT NULL,
    building_id integer,
    code text NOT NULL,
    srid integer DEFAULT 3857 NOT NULL,
    geom public.geometry(Polygon,3857),
    geom_4326 public.geometry(Polygon,4326) GENERATED ALWAYS AS ((public.st_transform(geom, 4326))::public.geometry(Polygon,4326)) STORED
);


--
-- Name: map_buildings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.map_buildings ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.map_buildings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: map_room_graph_links; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.map_room_graph_links (
    map_room_id integer NOT NULL,
    vertex_id integer,
    snap_distance_m double precision
);


--
-- Name: map_rooms; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.map_rooms (
    id integer NOT NULL,
    room_id integer,
    map_building_id integer,
    floor_id integer,
    source_fid bigint,
    properties jsonb DEFAULT '{}'::jsonb,
    geom public.geometry(MultiPolygon,3857),
    geom_4326 public.geometry(MultiPolygon,4326) GENERATED ALWAYS AS ((public.st_transform(geom, 4326))::public.geometry(MultiPolygon,4326)) STORED,
    centroid public.geometry(Point,3857) GENERATED ALWAYS AS ((public.st_pointonsurface(geom))::public.geometry(Point,3857)) STORED,
    centroid_4326 public.geometry(Point,4326) GENERATED ALWAYS AS ((public.st_transform(public.st_pointonsurface(geom), 4326))::public.geometry(Point,4326)) STORED
);


--
-- Name: map_rooms_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.map_rooms ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.map_rooms_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: media_files; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.media_files (
    id integer NOT NULL,
    title text NOT NULL,
    storage_id text,
    clean_storage_id text,
    original_mime text,
    detected_mime text,
    file_size integer,
    status text DEFAULT 'quarantined'::text NOT NULL,
    rejection_reason text,
    metadata jsonb,
    uploaded_by_account_id uuid,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    scanning_started_at timestamp without time zone,
    sanitize_attempts integer DEFAULT 0 NOT NULL,
    available_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    locked_by text,
    locked_at timestamp without time zone
);


--
-- Name: media_files_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.media_files ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.media_files_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: rooms; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rooms (
    id integer NOT NULL,
    building_id integer NOT NULL,
    room_type_id integer NOT NULL,
    name character varying(30),
    number character varying(20),
    capacity integer,
    CONSTRAINT rooms_capacity_positive CHECK (true)
);


--
-- Name: semesters; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.semesters (
    id integer NOT NULL,
    number integer DEFAULT 1 NOT NULL,
    start_year integer NOT NULL,
    end_year integer NOT NULL
);


--
-- Name: student_group_semesters; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.student_group_semesters (
    id integer NOT NULL,
    students_now integer DEFAULT 1,
    duration integer NOT NULL,
    semester_id integer NOT NULL,
    group_id integer NOT NULL
);


--
-- Name: study_load_requirements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.study_load_requirements (
    id integer NOT NULL,
    stream_id integer NOT NULL,
    activity_type_id integer NOT NULL,
    hours_per_event integer DEFAULT 2,
    requires_consecutive_pairs boolean DEFAULT false,
    split_strategy character varying(10),
    hours_assigned integer
);


--
-- Name: subjects; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.subjects (
    id integer NOT NULL,
    name character varying(50) NOT NULL,
    short_name character varying(50) NOT NULL,
    legacy_full_name text
);


--
-- Name: teacher_on_kafedras; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.teacher_on_kafedras (
    id integer NOT NULL,
    teacher_id integer NOT NULL,
    kafedra_id integer NOT NULL,
    pochasovoy integer DEFAULT 0
);


--
-- Name: teachers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.teachers (
    id integer NOT NULL,
    post_id integer NOT NULL,
    academic_degree_id integer NOT NULL,
    academic_title_id integer NOT NULL,
    first_name character varying(50) NOT NULL,
    middle_name character varying(50) NOT NULL,
    last_name character varying(50) NOT NULL,
    sovmestitel integer,
    prep_code text
);


--
-- Name: teaching_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.teaching_assignments (
    id integer NOT NULL,
    load_requirement_id integer NOT NULL,
    teacher_on_kafedra_id integer NOT NULL
);


--
-- Name: mv_room_reservations; Type: MATERIALIZED VIEW; Schema: public; Owner: -
--

CREATE MATERIALIZED VIEW public.mv_room_reservations AS
 SELECT arr.id AS reference_id,
    arr.room_id,
    r.name AS room_name,
    r.number AS room_number,
    arr.priority_level,
    ta.id AS teaching_assignment_id,
    ta.teacher_on_kafedra_id,
    tok.teacher_id,
    (((((t.last_name)::text || ' '::text) || (t.first_name)::text) || ' '::text) || (t.middle_name)::text) AS teacher_fio,
    tok.kafedra_id,
    kaf.faculty_id,
    kaf.name AS kafedra_name,
    slr.id AS requirement_id,
    slr.activity_type_id,
    at_.name AS activity_type_name,
    cs.subject_id,
    sub.name AS subject_name,
    sub.short_name AS subject_short_name,
    sgst.semester_id,
    sem.start_year,
    sem.end_year,
    sem.number AS semester_number
   FROM (((((((((((public.assignment_room_references arr
     JOIN public.rooms r ON ((r.id = arr.room_id)))
     JOIN public.teaching_assignments ta ON ((ta.id = arr.teaching_assignment_id)))
     JOIN public.teacher_on_kafedras tok ON ((tok.id = ta.teacher_on_kafedra_id)))
     JOIN public.teachers t ON ((t.id = tok.teacher_id)))
     JOIN public.kafedras kaf ON ((kaf.id = tok.kafedra_id)))
     JOIN public.study_load_requirements slr ON ((slr.id = ta.load_requirement_id)))
     JOIN public.curriculum_streams cs ON ((cs.id = slr.stream_id)))
     JOIN public.subjects sub ON ((sub.id = cs.subject_id)))
     JOIN public.activity_types at_ ON ((at_.id = slr.activity_type_id)))
     JOIN public.student_group_semesters sgst ON ((sgst.id = cs.group_semester_id)))
     JOIN public.semesters sem ON ((sem.id = sgst.semester_id)))
  WITH NO DATA;


--
-- Name: teacher_time_constraints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.teacher_time_constraints (
    id integer NOT NULL,
    teacher_id integer NOT NULL,
    time_slot_id integer NOT NULL,
    week_type_id integer NOT NULL,
    day_of_week integer NOT NULL,
    is_available boolean DEFAULT false,
    semester_id integer NOT NULL,
    CONSTRAINT teacher_time_constraints_day_check CHECK (((day_of_week >= 1) AND (day_of_week <= 6)))
);


--
-- Name: time_slots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.time_slots (
    id integer NOT NULL,
    call_number integer,
    start_time timestamp without time zone NOT NULL,
    end_time timestamp without time zone NOT NULL
);


--
-- Name: week_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.week_types (
    id integer NOT NULL,
    name character varying(20) NOT NULL,
    code character varying(50) NOT NULL
);


--
-- Name: mv_teacher_time_constraints; Type: MATERIALIZED VIEW; Schema: public; Owner: -
--

CREATE MATERIALIZED VIEW public.mv_teacher_time_constraints AS
 SELECT ttc.id AS constraint_id,
    ttc.teacher_id,
    (((((t.last_name)::text || ' '::text) || (t.first_name)::text) || ' '::text) || (t.middle_name)::text) AS teacher_fio,
    ttc.semester_id,
    sem.start_year,
    sem.end_year,
    sem.number AS semester_number,
    ttc.time_slot_id,
    ts.start_time AS time_slot_start_time,
    ts.end_time AS time_slot_end_time,
    ttc.week_type_id,
    wt.name AS week_type_name,
    ttc.day_of_week,
    ttc.is_available
   FROM ((((public.teacher_time_constraints ttc
     JOIN public.teachers t ON ((t.id = ttc.teacher_id)))
     JOIN public.semesters sem ON ((sem.id = ttc.semester_id)))
     JOIN public.time_slots ts ON ((ts.id = ttc.time_slot_id)))
     JOIN public.week_types wt ON ((wt.id = ttc.week_type_id)))
  WITH NO DATA;


--
-- Name: specialities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.specialities (
    id integer NOT NULL,
    faculty_id integer NOT NULL,
    name text NOT NULL,
    duration_of_study integer NOT NULL,
    legacy_placeholder boolean DEFAULT false NOT NULL
);


--
-- Name: student_groups; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.student_groups (
    id integer NOT NULL,
    year_of_admission date,
    speciality_id integer NOT NULL,
    funding_basis text DEFAULT 'free'::text NOT NULL,
    CONSTRAINT student_groups_funding_basis_check CHECK ((funding_basis = ANY (ARRAY['free'::text, 'paid'::text])))
);


--
-- Name: mv_teaching_load; Type: MATERIALIZED VIEW; Schema: public; Owner: -
--

CREATE MATERIALIZED VIEW public.mv_teaching_load AS
 SELECT cs.id AS stream_id,
    cs.group_semester_id,
    cs.subject_id,
    cs.kafedra_id,
    cs.course,
    sgst.group_id,
    sg.year_of_admission AS group_year_of_admission,
    sgst.students_now,
    sgst.semester_id,
    sem.start_year,
    sem.end_year,
    sem.number AS semester_number,
    sp.id AS speciality_id,
    sp.name AS speciality_name,
    f.id AS faculty_id,
    f.name AS faculty_name,
    sub.name AS subject_name,
    sub.short_name AS subject_short_name,
    kaf.name AS kafedra_name,
    slr.id AS requirement_id,
    slr.activity_type_id,
    at_.name AS activity_type_name,
    slr.hours_assigned,
    slr.hours_per_event,
    slr.requires_consecutive_pairs,
    slr.split_strategy
   FROM (((((((((public.curriculum_streams cs
     JOIN public.student_group_semesters sgst ON ((sgst.id = cs.group_semester_id)))
     JOIN public.semesters sem ON ((sem.id = sgst.semester_id)))
     JOIN public.student_groups sg ON ((sg.id = sgst.group_id)))
     JOIN public.specialities sp ON ((sp.id = sg.speciality_id)))
     JOIN public.faculties f ON ((f.id = sp.faculty_id)))
     JOIN public.subjects sub ON ((sub.id = cs.subject_id)))
     JOIN public.kafedras kaf ON ((kaf.id = cs.kafedra_id)))
     JOIN public.study_load_requirements slr ON ((slr.stream_id = cs.id)))
     JOIN public.activity_types at_ ON ((at_.id = slr.activity_type_id)))
  WITH NO DATA;


--
-- Name: notice_export_files; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notice_export_files (
    id integer NOT NULL,
    job_id uuid NOT NULL,
    teacher_id integer,
    role text NOT NULL,
    storage_id text NOT NULL,
    filename text NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    CONSTRAINT notice_export_files_role_check CHECK ((role = ANY (ARRAY['merged'::text, 'teacher'::text])))
);


--
-- Name: notice_export_files_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.notice_export_files ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.notice_export_files_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: notice_export_jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notice_export_jobs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    kind text NOT NULL,
    status text DEFAULT 'queued'::text NOT NULL,
    teacher_id integer,
    kafedra_id integer,
    semester_id integer NOT NULL,
    period_kind text NOT NULL,
    teacher_ids jsonb DEFAULT '[]'::jsonb NOT NULL,
    storage_id text,
    requested_by_account_id uuid NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    available_at timestamp without time zone DEFAULT now() NOT NULL,
    processing_started_at timestamp without time zone,
    locked_by text,
    locked_at timestamp without time zone,
    last_error text,
    completed_at timestamp without time zone,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    CONSTRAINT notice_export_jobs_kind_check CHECK ((kind = ANY (ARRAY['teacher'::text, 'kafedra_batch'::text]))),
    CONSTRAINT notice_export_jobs_period_check CHECK ((period_kind = ANY (ARRAY['lecture_week'::text, 'exam_session'::text]))),
    CONSTRAINT notice_export_jobs_source_check CHECK ((((kind = 'teacher'::text) AND (teacher_id IS NOT NULL) AND (kafedra_id IS NULL)) OR ((kind = 'kafedra_batch'::text) AND (kafedra_id IS NOT NULL) AND (teacher_id IS NULL)))),
    CONSTRAINT notice_export_jobs_status_check CHECK ((status = ANY (ARRAY['queued'::text, 'processing'::text, 'done'::text, 'failed'::text])))
);


--
-- Name: posts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.posts (
    id integer NOT NULL,
    name character varying(255) NOT NULL,
    short_name character varying(10) NOT NULL
);


--
-- Name: posts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.posts ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.posts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: room_avialabilities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.room_avialabilities (
    id integer NOT NULL,
    room_id integer NOT NULL,
    aviability_type_id integer NOT NULL,
    name character varying(30) NOT NULL,
    number integer
);


--
-- Name: room_avialabilities_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.room_avialabilities ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.room_avialabilities_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: room_reservations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.room_reservations (
    id integer NOT NULL,
    room_id integer NOT NULL,
    teacher_id integer NOT NULL,
    time_slot_id integer NOT NULL,
    created_by_id uuid NOT NULL,
    reserved_date date NOT NULL,
    purpose text,
    status text DEFAULT 'active'::text NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT room_reservations_status_check CHECK ((status = ANY (ARRAY['active'::text, 'cancelled'::text])))
);


--
-- Name: room_reservations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.room_reservations ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.room_reservations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: room_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.room_types (
    id integer NOT NULL,
    activity_type_id integer NOT NULL,
    name character varying(25) NOT NULL
);


--
-- Name: room_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.room_types ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.room_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: rooms_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.rooms ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.rooms_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: schedule_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schedule_events (
    id integer NOT NULL,
    load_requirement_id integer NOT NULL,
    time_slot_id integer NOT NULL,
    room_id integer,
    week_type_id integer NOT NULL,
    status character varying(25) NOT NULL,
    subgroup_number integer DEFAULT 0 NOT NULL,
    is_manual_change boolean DEFAULT false,
    change_reason text,
    error text,
    sovmestitel integer,
    day_of_week integer NOT NULL,
    specific_date date,
    event_batch_id uuid DEFAULT gen_random_uuid() NOT NULL
);


--
-- Name: schedule_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.schedule_events ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.schedule_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: schedule_generation_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schedule_generation_runs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    scope_type text NOT NULL,
    faculty_id integer,
    semester_id integer NOT NULL,
    requested_by_account_id uuid NOT NULL,
    status text DEFAULT 'queued'::text NOT NULL,
    phase text DEFAULT 'queued'::text NOT NULL,
    progress jsonb DEFAULT '{}'::jsonb NOT NULL,
    snapshot jsonb NOT NULL,
    proposal jsonb,
    findings jsonb DEFAULT '[]'::jsonb NOT NULL,
    source_digest character varying(64) NOT NULL,
    revision integer DEFAULT 0 NOT NULL,
    event_sequence integer DEFAULT 0 NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    available_at timestamp without time zone DEFAULT now() NOT NULL,
    locked_by text,
    locked_at timestamp without time zone,
    error_code text,
    completed_at timestamp without time zone,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    published_at timestamp without time zone,
    progress_token_digest character varying(64),
    CONSTRAINT schedule_generation_revision_check CHECK (((revision >= 0) AND (event_sequence >= 0))),
    CONSTRAINT schedule_generation_scope_check CHECK ((((scope_type = 'faculty'::text) AND (faculty_id IS NOT NULL)) OR ((scope_type = 'university'::text) AND (faculty_id IS NULL)))),
    CONSTRAINT schedule_generation_status_check CHECK ((status = ANY (ARRAY['queued'::text, 'processing'::text, 'proposed'::text, 'infeasible'::text, 'failed'::text, 'cancelled'::text, 'published'::text])))
);


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    filename text NOT NULL
);


--
-- Name: security_audit_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.security_audit_events (
    id integer NOT NULL,
    actor_account_id uuid,
    action text NOT NULL,
    entity_type text NOT NULL,
    entity_id text,
    before_data jsonb,
    after_data jsonb,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: security_audit_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.security_audit_events ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.security_audit_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: semesters_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.semesters ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.semesters_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: specialities_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.specialities ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.specialities_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: student_group_semester_periods; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.student_group_semester_periods (
    id integer NOT NULL,
    student_group_semester_id integer NOT NULL,
    period_kind text NOT NULL,
    start_date date NOT NULL,
    end_date date NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT sgsp_date_order_check CHECK ((end_date >= start_date)),
    CONSTRAINT sgsp_period_kind_check CHECK ((period_kind = ANY (ARRAY['semester'::text, 'lecture_week'::text, 'credit_week'::text, 'exam_session'::text])))
);


--
-- Name: student_group_semester_periods_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.student_group_semester_periods ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.student_group_semester_periods_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: student_group_semesters_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.student_group_semesters ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.student_group_semesters_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: student_groups_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.student_groups ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.student_groups_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: study_load_requirements_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.study_load_requirements ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.study_load_requirements_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: subjects_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.subjects ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.subjects_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: teacher_on_kafedras_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.teacher_on_kafedras ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.teacher_on_kafedras_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: teacher_schedule_wishes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.teacher_schedule_wishes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    teacher_id integer NOT NULL,
    semester_id integer NOT NULL,
    submitted_by_account_id uuid NOT NULL,
    reviewed_by_account_id uuid,
    source_text character varying(2000) NOT NULL,
    compiled_proposals jsonb DEFAULT '[]'::jsonb NOT NULL,
    findings jsonb DEFAULT '[]'::jsonb NOT NULL,
    compiler_version character varying(40) NOT NULL,
    status character varying(20) DEFAULT 'submitted'::character varying NOT NULL,
    revision integer DEFAULT 0 NOT NULL,
    submitted_at timestamp without time zone DEFAULT now() NOT NULL,
    reviewed_at timestamp without time zone,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    context_fingerprint character varying(64),
    load_requirement_id integer,
    CONSTRAINT teacher_schedule_wishes_revision_check CHECK ((revision >= 0)),
    CONSTRAINT teacher_schedule_wishes_status_check CHECK (((status)::text = ANY ((ARRAY['submitted'::character varying, 'review'::character varying, 'approved'::character varying, 'rejected'::character varying])::text[]))),
    CONSTRAINT teacher_schedule_wishes_text_check CHECK (((length(btrim((source_text)::text)) >= 1) AND (length(btrim((source_text)::text)) <= 2000)))
);


--
-- Name: teacher_time_constraints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.teacher_time_constraints ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.teacher_time_constraints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: teachers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.teachers ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.teachers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: teaching_assignments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.teaching_assignments ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.teaching_assignments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: time_slots_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.time_slots ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.time_slots_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: vertical_transitions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vertical_transitions (
    id bigint NOT NULL,
    floor_id integer,
    source_fid bigint,
    group_id integer,
    transition_type text DEFAULT 'stair'::text,
    name text,
    properties jsonb DEFAULT '{}'::jsonb,
    geom public.geometry(Point,3857),
    geom_4326 public.geometry(Point,4326) GENERATED ALWAYS AS ((public.st_transform(geom, 4326))::public.geometry(Point,4326)) STORED
);


--
-- Name: vertical_transitions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.vertical_transitions ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.vertical_transitions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: vertices; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vertices (
    id bigint NOT NULL,
    floor_id integer,
    coord_hash text,
    geom public.geometry(PointZ,3857),
    geom_2d public.geometry(Point,3857) GENERATED ALWAYS AS ((public.st_force2d(geom))::public.geometry(Point,3857)) STORED,
    geom_4326 public.geometry(Point,4326) GENERATED ALWAYS AS ((public.st_transform(public.st_force2d(geom), 4326))::public.geometry(Point,4326)) STORED
);


--
-- Name: vertices_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.vertices ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.vertices_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: virtual_layers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.virtual_layers (
    id bigint NOT NULL,
    floor_id integer,
    source_fid bigint,
    layer_name text DEFAULT 'default'::text,
    properties jsonb DEFAULT '{}'::jsonb,
    geom public.geometry(Geometry,3857),
    geom_4326 public.geometry(Geometry,4326) GENERATED ALWAYS AS ((public.st_transform(geom, 4326))::public.geometry(Geometry,4326)) STORED
);


--
-- Name: virtual_layers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.virtual_layers ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.virtual_layers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: week_parity_anchors; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.week_parity_anchors (
    id integer NOT NULL,
    week_start date NOT NULL,
    code text NOT NULL,
    CONSTRAINT week_parity_anchors_code_check CHECK ((code = ANY (ARRAY['odd'::text, 'even'::text]))),
    CONSTRAINT week_parity_anchors_week_start_check CHECK ((EXTRACT(isodow FROM week_start) = (1)::numeric))
);


--
-- Name: week_parity_anchors_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.week_parity_anchors ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.week_parity_anchors_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: week_parity_overrides; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.week_parity_overrides (
    id integer NOT NULL,
    week_start date NOT NULL,
    code text NOT NULL,
    CONSTRAINT week_parity_overrides_code_check CHECK ((code = ANY (ARRAY['odd'::text, 'even'::text]))),
    CONSTRAINT week_parity_overrides_week_start_check CHECK ((EXTRACT(isodow FROM week_start) = (1)::numeric))
);


--
-- Name: week_parity_overrides_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.week_parity_overrides ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.week_parity_overrides_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: week_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.week_types ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.week_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: weekday_transfers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.weekday_transfers (
    id integer NOT NULL,
    student_group_id integer,
    created_by_id uuid NOT NULL,
    transfer_date date NOT NULL,
    follows_weekday integer NOT NULL,
    reason text,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT weekday_transfers_weekday_check CHECK ((follows_weekday >= 1)),
    CONSTRAINT weekday_transfers_weekday_check2 CHECK ((follows_weekday <= 6))
);


--
-- Name: weekday_transfers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.weekday_transfers ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.weekday_transfers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: excel_processor_schemas id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_schemas ALTER COLUMN id SET DEFAULT nextval('public.excel_processor_schemas_id_seq'::regclass);


--
-- Name: academic_degrees academic_degrees_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.academic_degrees
    ADD CONSTRAINT academic_degrees_pkey PRIMARY KEY (id);


--
-- Name: academic_titles academic_titles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.academic_titles
    ADD CONSTRAINT academic_titles_pkey PRIMARY KEY (id);


--
-- Name: account_permission_grants account_permission_grants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account_permission_grants
    ADD CONSTRAINT account_permission_grants_pkey PRIMARY KEY (id);


--
-- Name: account_scopes account_scopes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account_scopes
    ADD CONSTRAINT account_scopes_pkey PRIMARY KEY (id);


--
-- Name: accounts accounts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.accounts
    ADD CONSTRAINT accounts_pkey PRIMARY KEY (id);


--
-- Name: activity_type_period_rules activity_type_period_rules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_type_period_rules
    ADD CONSTRAINT activity_type_period_rules_pkey PRIMARY KEY (id);


--
-- Name: activity_types activity_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_types
    ADD CONSTRAINT activity_types_pkey PRIMARY KEY (id);


--
-- Name: assignment_room_references assignment_room_references_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assignment_room_references
    ADD CONSTRAINT assignment_room_references_pkey PRIMARY KEY (id);


--
-- Name: audit_logs audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);


--
-- Name: aviability_types aviability_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.aviability_types
    ADD CONSTRAINT aviability_types_pkey PRIMARY KEY (id);


--
-- Name: building_types building_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.building_types
    ADD CONSTRAINT building_types_pkey PRIMARY KEY (id);


--
-- Name: buildings buildings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buildings
    ADD CONSTRAINT buildings_pkey PRIMARY KEY (id);


--
-- Name: curriculum_streams curriculum_streams_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_streams
    ADD CONSTRAINT curriculum_streams_pkey PRIMARY KEY (id);


--
-- Name: edges edges_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.edges
    ADD CONSTRAINT edges_pkey PRIMARY KEY (id);


--
-- Name: event_consumptions event_consumptions_consumer_event_uidx; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_consumptions
    ADD CONSTRAINT event_consumptions_consumer_event_uidx UNIQUE (consumer, event_id);


--
-- Name: event_consumptions event_consumptions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_consumptions
    ADD CONSTRAINT event_consumptions_pkey PRIMARY KEY (id);


--
-- Name: event_outbox event_outbox_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_outbox
    ADD CONSTRAINT event_outbox_pkey PRIMARY KEY (id);


--
-- Name: event_rooms event_rooms_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_rooms
    ADD CONSTRAINT event_rooms_pkey PRIMARY KEY (id);


--
-- Name: event_teachers event_teachers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_teachers
    ADD CONSTRAINT event_teachers_pkey PRIMARY KEY (id);


--
-- Name: event_transfers event_transfers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_transfers
    ADD CONSTRAINT event_transfers_pkey PRIMARY KEY (id);


--
-- Name: excel_files excel_files_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_files
    ADD CONSTRAINT excel_files_pkey PRIMARY KEY (id);


--
-- Name: excel_processor_imported_load_state excel_processor_imported_load_state_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_imported_load_state
    ADD CONSTRAINT excel_processor_imported_load_state_pkey PRIMARY KEY (requirement_id);


--
-- Name: excel_processor_imported_reference_field_state excel_processor_imported_reference_field_state_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_imported_reference_field_state
    ADD CONSTRAINT excel_processor_imported_reference_field_state_pkey PRIMARY KEY (entity_type, entity_id, field_name);


--
-- Name: excel_processor_imported_room_availability_state excel_processor_imported_room_availability_state_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_imported_room_availability_state
    ADD CONSTRAINT excel_processor_imported_room_availability_state_pkey PRIMARY KEY (availability_id);


--
-- Name: excel_processor_legacy_entities excel_processor_legacy_entities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_legacy_entities
    ADD CONSTRAINT excel_processor_legacy_entities_pkey PRIMARY KEY (entity_type, external_code);


--
-- Name: excel_processor_legacy_student_groups excel_processor_legacy_student_groups_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_legacy_student_groups
    ADD CONSTRAINT excel_processor_legacy_student_groups_pkey PRIMARY KEY (legacy_id);


--
-- Name: excel_processor_migrations excel_processor_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_migrations
    ADD CONSTRAINT excel_processor_migrations_pkey PRIMARY KEY (name);


--
-- Name: excel_processor_pending_assignments excel_processor_pending_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_pending_assignments
    ADD CONSTRAINT excel_processor_pending_assignments_pkey PRIMARY KEY (fingerprint);


--
-- Name: excel_processor_pending_room_equipment excel_processor_pending_room_equipment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_pending_room_equipment
    ADD CONSTRAINT excel_processor_pending_room_equipment_pkey PRIMARY KEY (fingerprint);


--
-- Name: excel_processor_schemas excel_processor_schemas_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_schemas
    ADD CONSTRAINT excel_processor_schemas_code_key UNIQUE (code);


--
-- Name: excel_processor_schemas excel_processor_schemas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_schemas
    ADD CONSTRAINT excel_processor_schemas_pkey PRIMARY KEY (id);


--
-- Name: excel_processor_source_blobs excel_processor_source_blobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_source_blobs
    ADD CONSTRAINT excel_processor_source_blobs_pkey PRIMARY KEY (content_sha256);


--
-- Name: excel_processor_source_rows excel_processor_source_rows_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_source_rows
    ADD CONSTRAINT excel_processor_source_rows_pkey PRIMARY KEY (file_id, sheet_index, row_number);


--
-- Name: excel_processor_source_workbooks excel_processor_source_workbooks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_source_workbooks
    ADD CONSTRAINT excel_processor_source_workbooks_pkey PRIMARY KEY (file_id);


--
-- Name: faculties faculties_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.faculties
    ADD CONSTRAINT faculties_pkey PRIMARY KEY (id);


--
-- Name: floor_edge_collections floor_edge_collections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.floor_edge_collections
    ADD CONSTRAINT floor_edge_collections_pkey PRIMARY KEY (id);


--
-- Name: floors floors_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.floors
    ADD CONSTRAINT floors_pkey PRIMARY KEY (id);


--
-- Name: holidays holidays_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.holidays
    ADD CONSTRAINT holidays_pkey PRIMARY KEY (id);


--
-- Name: semesters idx_semesters_unique_period; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.semesters
    ADD CONSTRAINT idx_semesters_unique_period UNIQUE (start_year, end_year, number);


--
-- Name: student_group_semesters idx_student_group_semesters_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.student_group_semesters
    ADD CONSTRAINT idx_student_group_semesters_unique UNIQUE (group_id, semester_id);


--
-- Name: teacher_on_kafedras idx_teacher_on_kafedras_unique_membership; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_on_kafedras
    ADD CONSTRAINT idx_teacher_on_kafedras_unique_membership UNIQUE (teacher_id, kafedra_id);


--
-- Name: teacher_time_constraints idx_teacher_time_constraints_unique_cell; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_time_constraints
    ADD CONSTRAINT idx_teacher_time_constraints_unique_cell UNIQUE (teacher_id, time_slot_id, week_type_id, day_of_week, semester_id);


--
-- Name: kafedras kafedras_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kafedras
    ADD CONSTRAINT kafedras_pkey PRIMARY KEY (id);


--
-- Name: map_buildings map_buildings_building_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_buildings
    ADD CONSTRAINT map_buildings_building_id_key UNIQUE (building_id);


--
-- Name: map_buildings map_buildings_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_buildings
    ADD CONSTRAINT map_buildings_code_key UNIQUE (code);


--
-- Name: map_buildings map_buildings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_buildings
    ADD CONSTRAINT map_buildings_pkey PRIMARY KEY (id);


--
-- Name: map_room_graph_links map_room_graph_links_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_room_graph_links
    ADD CONSTRAINT map_room_graph_links_pkey PRIMARY KEY (map_room_id);


--
-- Name: map_rooms map_rooms_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_rooms
    ADD CONSTRAINT map_rooms_pkey PRIMARY KEY (id);


--
-- Name: map_rooms map_rooms_room_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_rooms
    ADD CONSTRAINT map_rooms_room_id_key UNIQUE (room_id);


--
-- Name: media_files media_files_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.media_files
    ADD CONSTRAINT media_files_pkey PRIMARY KEY (id);


--
-- Name: notice_export_files notice_export_files_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notice_export_files
    ADD CONSTRAINT notice_export_files_pkey PRIMARY KEY (id);


--
-- Name: notice_export_jobs notice_export_jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notice_export_jobs
    ADD CONSTRAINT notice_export_jobs_pkey PRIMARY KEY (id);


--
-- Name: posts posts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posts
    ADD CONSTRAINT posts_pkey PRIMARY KEY (id);


--
-- Name: room_avialabilities room_avialabilities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_avialabilities
    ADD CONSTRAINT room_avialabilities_pkey PRIMARY KEY (id);


--
-- Name: room_reservations room_reservations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_reservations
    ADD CONSTRAINT room_reservations_pkey PRIMARY KEY (id);


--
-- Name: room_types room_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_types
    ADD CONSTRAINT room_types_pkey PRIMARY KEY (id);


--
-- Name: rooms rooms_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rooms
    ADD CONSTRAINT rooms_pkey PRIMARY KEY (id);


--
-- Name: schedule_events schedule_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_events
    ADD CONSTRAINT schedule_events_pkey PRIMARY KEY (id);


--
-- Name: schedule_generation_runs schedule_generation_runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_generation_runs
    ADD CONSTRAINT schedule_generation_runs_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (filename);


--
-- Name: security_audit_events security_audit_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_audit_events
    ADD CONSTRAINT security_audit_events_pkey PRIMARY KEY (id);


--
-- Name: semesters semesters_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.semesters
    ADD CONSTRAINT semesters_pkey PRIMARY KEY (id);


--
-- Name: specialities specialities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.specialities
    ADD CONSTRAINT specialities_pkey PRIMARY KEY (id);


--
-- Name: student_group_semester_periods student_group_semester_periods_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.student_group_semester_periods
    ADD CONSTRAINT student_group_semester_periods_pkey PRIMARY KEY (id);


--
-- Name: student_group_semesters student_group_semesters_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.student_group_semesters
    ADD CONSTRAINT student_group_semesters_pkey PRIMARY KEY (id);


--
-- Name: student_groups student_groups_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.student_groups
    ADD CONSTRAINT student_groups_pkey PRIMARY KEY (id);


--
-- Name: study_load_requirements study_load_requirements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_load_requirements
    ADD CONSTRAINT study_load_requirements_pkey PRIMARY KEY (id);


--
-- Name: subjects subjects_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subjects
    ADD CONSTRAINT subjects_pkey PRIMARY KEY (id);


--
-- Name: teacher_on_kafedras teacher_on_kafedras_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_on_kafedras
    ADD CONSTRAINT teacher_on_kafedras_pkey PRIMARY KEY (id);


--
-- Name: teacher_schedule_wishes teacher_schedule_wishes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_schedule_wishes
    ADD CONSTRAINT teacher_schedule_wishes_pkey PRIMARY KEY (id);


--
-- Name: teacher_time_constraints teacher_time_constraints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_time_constraints
    ADD CONSTRAINT teacher_time_constraints_pkey PRIMARY KEY (id);


--
-- Name: teachers teachers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teachers
    ADD CONSTRAINT teachers_pkey PRIMARY KEY (id);


--
-- Name: teaching_assignments teaching_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teaching_assignments
    ADD CONSTRAINT teaching_assignments_pkey PRIMARY KEY (id);


--
-- Name: time_slots time_slots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.time_slots
    ADD CONSTRAINT time_slots_pkey PRIMARY KEY (id);


--
-- Name: activity_type_period_rules ux_activity_type_period_rules; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_type_period_rules
    ADD CONSTRAINT ux_activity_type_period_rules UNIQUE (activity_type_id, period_kind);


--
-- Name: vertical_transitions vertical_transitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vertical_transitions
    ADD CONSTRAINT vertical_transitions_pkey PRIMARY KEY (id);


--
-- Name: vertices vertices_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vertices
    ADD CONSTRAINT vertices_pkey PRIMARY KEY (id);


--
-- Name: virtual_layers virtual_layers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.virtual_layers
    ADD CONSTRAINT virtual_layers_pkey PRIMARY KEY (id);


--
-- Name: week_parity_anchors week_parity_anchors_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.week_parity_anchors
    ADD CONSTRAINT week_parity_anchors_pkey PRIMARY KEY (id);


--
-- Name: week_parity_anchors week_parity_anchors_week_start_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.week_parity_anchors
    ADD CONSTRAINT week_parity_anchors_week_start_key UNIQUE (week_start);


--
-- Name: week_parity_overrides week_parity_overrides_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.week_parity_overrides
    ADD CONSTRAINT week_parity_overrides_pkey PRIMARY KEY (id);


--
-- Name: week_parity_overrides week_parity_overrides_week_start_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.week_parity_overrides
    ADD CONSTRAINT week_parity_overrides_week_start_key UNIQUE (week_start);


--
-- Name: week_types week_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.week_types
    ADD CONSTRAINT week_types_pkey PRIMARY KEY (id);


--
-- Name: weekday_transfers weekday_transfers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.weekday_transfers
    ADD CONSTRAINT weekday_transfers_pkey PRIMARY KEY (id);


--
-- Name: account_permission_grants_scope_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX account_permission_grants_scope_idx ON public.account_permission_grants USING btree (permission, scope_type, scope_id);


--
-- Name: account_permission_grants_unique_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX account_permission_grants_unique_idx ON public.account_permission_grants USING btree (account_id, permission, scope_type, scope_id);


--
-- Name: account_scopes_faculty_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX account_scopes_faculty_id_index ON public.account_scopes USING btree (faculty_id);


--
-- Name: account_scopes_kafedra_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX account_scopes_kafedra_id_index ON public.account_scopes USING btree (kafedra_id);


--
-- Name: account_scopes_unique_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX account_scopes_unique_idx ON public.account_scopes USING btree (account_id, faculty_id, kafedra_id);


--
-- Name: accounts_email_unique_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX accounts_email_unique_idx ON public.accounts USING btree (lower(email));


--
-- Name: accounts_teacher_id_unique_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX accounts_teacher_id_unique_idx ON public.accounts USING btree (teacher_id) WHERE (teacher_id IS NOT NULL);


--
-- Name: assignment_room_references_room_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX assignment_room_references_room_id_index ON public.assignment_room_references USING btree (room_id);


--
-- Name: assignment_room_references_teaching_assignment_id_room_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX assignment_room_references_teaching_assignment_id_room_id_index ON public.assignment_room_references USING btree (teaching_assignment_id, room_id);


--
-- Name: audit_logs_created_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_logs_created_at_index ON public.audit_logs USING btree (created_at);


--
-- Name: audit_logs_entity_type_entity_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_logs_entity_type_entity_id_index ON public.audit_logs USING btree (entity_type, entity_id);


--
-- Name: audit_logs_user_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_logs_user_id_index ON public.audit_logs USING btree (user_id);


--
-- Name: buildings_building_type_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX buildings_building_type_id_index ON public.buildings USING btree (building_type_id);


--
-- Name: curriculum_streams_group_semester_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX curriculum_streams_group_semester_id_index ON public.curriculum_streams USING btree (group_semester_id);


--
-- Name: curriculum_streams_kafedra_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX curriculum_streams_kafedra_id_index ON public.curriculum_streams USING btree (kafedra_id);


--
-- Name: curriculum_streams_subject_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX curriculum_streams_subject_id_index ON public.curriculum_streams USING btree (subject_id);


--
-- Name: edges_edge_type_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX edges_edge_type_index ON public.edges USING btree (edge_type);


--
-- Name: edges_floor_from_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX edges_floor_from_id_index ON public.edges USING btree (floor_from_id);


--
-- Name: edges_floor_to_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX edges_floor_to_id_index ON public.edges USING btree (floor_to_id);


--
-- Name: edges_geom_2d_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX edges_geom_2d_index ON public.edges USING gist (geom_2d);


--
-- Name: edges_group_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX edges_group_id_index ON public.edges USING btree (group_id);


--
-- Name: edges_properties_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX edges_properties_index ON public.edges USING gin (properties);


--
-- Name: edges_source_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX edges_source_index ON public.edges USING btree (source);


--
-- Name: edges_target_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX edges_target_index ON public.edges USING btree (target);


--
-- Name: event_consumptions_processed_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX event_consumptions_processed_at_index ON public.event_consumptions USING btree (processed_at);


--
-- Name: event_outbox_claim_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX event_outbox_claim_idx ON public.event_outbox USING btree (status, available_at, locked_at);


--
-- Name: event_outbox_status_available_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX event_outbox_status_available_at_index ON public.event_outbox USING btree (status, available_at);


--
-- Name: event_teachers_event_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX event_teachers_event_id_index ON public.event_teachers USING btree (event_id);


--
-- Name: event_teachers_event_tok_unique_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX event_teachers_event_tok_unique_idx ON public.event_teachers USING btree (event_id, teacher_on_kafedra_id);


--
-- Name: event_teachers_teacher_on_kafedra_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX event_teachers_teacher_on_kafedra_id_index ON public.event_teachers USING btree (teacher_on_kafedra_id);


--
-- Name: event_transfers_created_by_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX event_transfers_created_by_id_index ON public.event_transfers USING btree (created_by_id);


--
-- Name: event_transfers_new_room_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX event_transfers_new_room_id_index ON public.event_transfers USING btree (new_room_id);


--
-- Name: event_transfers_new_time_slot_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX event_transfers_new_time_slot_id_index ON public.event_transfers USING btree (new_time_slot_id);


--
-- Name: excel_files_semester_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX excel_files_semester_id_index ON public.excel_files USING btree (semester_id);


--
-- Name: excel_files_uploaded_by_account_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX excel_files_uploaded_by_account_id_index ON public.excel_files USING btree (uploaded_by_account_id);


--
-- Name: floor_edge_collections_floor_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX floor_edge_collections_floor_id_index ON public.floor_edge_collections USING btree (floor_id);


--
-- Name: floor_edge_collections_geom_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX floor_edge_collections_geom_index ON public.floor_edge_collections USING gist (geom);


--
-- Name: floor_edge_collections_properties_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX floor_edge_collections_properties_index ON public.floor_edge_collections USING gin (properties);


--
-- Name: holidays_created_by_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX holidays_created_by_id_index ON public.holidays USING btree (created_by_id);


--
-- Name: holidays_makeup_date_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX holidays_makeup_date_index ON public.holidays USING btree (makeup_date);


--
-- Name: idx_buildings_external_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_buildings_external_code ON public.buildings USING btree (external_code);


--
-- Name: idx_event_rooms_room; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_event_rooms_room ON public.event_rooms USING btree (room_id);


--
-- Name: idx_excel_processor_legacy_entity_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_excel_processor_legacy_entity_id ON public.excel_processor_legacy_entities USING btree (entity_type, entity_id);


--
-- Name: idx_excel_processor_legacy_group_cohort; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_excel_processor_legacy_group_cohort ON public.excel_processor_legacy_student_groups USING btree (group_id);


--
-- Name: idx_excel_processor_pending_assignments_semester; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_excel_processor_pending_assignments_semester ON public.excel_processor_pending_assignments USING btree (semester_id);


--
-- Name: idx_excel_processor_pending_room_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_excel_processor_pending_room_code ON public.excel_processor_pending_room_equipment USING btree (room_code);


--
-- Name: idx_kafedras_name_trgm; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_kafedras_name_trgm ON public.kafedras USING gin (name public.gin_trgm_ops);


--
-- Name: idx_kafedras_short_name_trgm; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_kafedras_short_name_trgm ON public.kafedras USING gin (short_name public.gin_trgm_ops);


--
-- Name: idx_map_rooms_centroid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_map_rooms_centroid ON public.map_rooms USING gist (centroid);


--
-- Name: idx_map_rooms_floor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_map_rooms_floor_id ON public.map_rooms USING btree (floor_id);


--
-- Name: idx_map_rooms_geom; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_map_rooms_geom ON public.map_rooms USING gist (geom);


--
-- Name: idx_map_rooms_properties; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_map_rooms_properties ON public.map_rooms USING gin (properties);


--
-- Name: idx_mv_room_reservations_ref_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_mv_room_reservations_ref_id ON public.mv_room_reservations USING btree (reference_id);


--
-- Name: idx_mv_teacher_constraints_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_mv_teacher_constraints_id ON public.mv_teacher_time_constraints USING btree (constraint_id);


--
-- Name: idx_mv_teaching_load_req_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_mv_teaching_load_req_id ON public.mv_teaching_load USING btree (requirement_id);


--
-- Name: idx_schedule_events_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_schedule_events_batch_id ON public.schedule_events USING btree (event_batch_id);


--
-- Name: idx_schedule_events_date_occupancy; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_schedule_events_date_occupancy ON public.schedule_events USING btree (room_id, time_slot_id, specific_date);


--
-- Name: idx_schedule_events_occupancy; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_schedule_events_occupancy ON public.schedule_events USING btree (room_id, time_slot_id, week_type_id, day_of_week);


--
-- Name: idx_subjects_name_trgm; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_subjects_name_trgm ON public.subjects USING gin (name public.gin_trgm_ops);


--
-- Name: idx_subjects_short_name_trgm; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_subjects_short_name_trgm ON public.subjects USING gin (short_name public.gin_trgm_ops);


--
-- Name: idx_teachers_fio_trgm; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_teachers_fio_trgm ON public.teachers USING gin (((((((last_name)::text || ' '::text) || (first_name)::text) || ' '::text) || (middle_name)::text)) public.gin_trgm_ops);


--
-- Name: idx_teachers_prep_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_teachers_prep_code ON public.teachers USING btree (prep_code);


--
-- Name: index_media_files_status_available_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_media_files_status_available_at ON public.media_files USING btree (status, available_at);


--
-- Name: kafedras_faculty_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX kafedras_faculty_id_index ON public.kafedras USING btree (faculty_id);


--
-- Name: map_room_graph_links_vertex_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX map_room_graph_links_vertex_id_index ON public.map_room_graph_links USING btree (vertex_id);


--
-- Name: map_rooms_map_building_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX map_rooms_map_building_id_index ON public.map_rooms USING btree (map_building_id);


--
-- Name: media_files_status_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX media_files_status_index ON public.media_files USING btree (status);


--
-- Name: media_files_uploaded_by_account_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX media_files_uploaded_by_account_id_index ON public.media_files USING btree (uploaded_by_account_id);


--
-- Name: notice_export_files_unique_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX notice_export_files_unique_idx ON public.notice_export_files USING btree (job_id, role, teacher_id);


--
-- Name: notice_export_jobs_claim_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notice_export_jobs_claim_idx ON public.notice_export_jobs USING btree (status, available_at, locked_at);


--
-- Name: notice_export_jobs_kafedra_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notice_export_jobs_kafedra_id_index ON public.notice_export_jobs USING btree (kafedra_id);


--
-- Name: notice_export_jobs_requested_by_account_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notice_export_jobs_requested_by_account_id_index ON public.notice_export_jobs USING btree (requested_by_account_id);


--
-- Name: notice_export_jobs_teacher_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notice_export_jobs_teacher_id_index ON public.notice_export_jobs USING btree (teacher_id);


--
-- Name: room_avialabilities_aviability_type_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX room_avialabilities_aviability_type_id_index ON public.room_avialabilities USING btree (aviability_type_id);


--
-- Name: room_avialabilities_room_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX room_avialabilities_room_id_index ON public.room_avialabilities USING btree (room_id);


--
-- Name: room_reservations_created_by_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX room_reservations_created_by_id_index ON public.room_reservations USING btree (created_by_id);


--
-- Name: room_reservations_reserved_date_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX room_reservations_reserved_date_index ON public.room_reservations USING btree (reserved_date);


--
-- Name: room_reservations_teacher_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX room_reservations_teacher_id_index ON public.room_reservations USING btree (teacher_id);


--
-- Name: room_reservations_time_slot_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX room_reservations_time_slot_id_index ON public.room_reservations USING btree (time_slot_id);


--
-- Name: room_types_activity_type_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX room_types_activity_type_id_index ON public.room_types USING btree (activity_type_id);


--
-- Name: rooms_building_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rooms_building_id_index ON public.rooms USING btree (building_id);


--
-- Name: rooms_room_type_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rooms_room_type_id_index ON public.rooms USING btree (room_type_id);


--
-- Name: schedule_events_load_requirement_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX schedule_events_load_requirement_id_index ON public.schedule_events USING btree (load_requirement_id);


--
-- Name: schedule_events_time_slot_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX schedule_events_time_slot_id_index ON public.schedule_events USING btree (time_slot_id);


--
-- Name: schedule_events_week_type_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX schedule_events_week_type_id_index ON public.schedule_events USING btree (week_type_id);


--
-- Name: schedule_generation_runs_claim_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX schedule_generation_runs_claim_idx ON public.schedule_generation_runs USING btree (status, available_at, locked_at);


--
-- Name: schedule_generation_runs_owner_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX schedule_generation_runs_owner_idx ON public.schedule_generation_runs USING btree (requested_by_account_id, created_at);


--
-- Name: schedule_generation_runs_scope_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX schedule_generation_runs_scope_idx ON public.schedule_generation_runs USING btree (faculty_id, semester_id, status);


--
-- Name: security_audit_events_actor_account_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX security_audit_events_actor_account_id_index ON public.security_audit_events USING btree (actor_account_id);


--
-- Name: security_audit_events_created_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX security_audit_events_created_at_index ON public.security_audit_events USING btree (created_at);


--
-- Name: security_audit_events_entity_type_entity_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX security_audit_events_entity_type_entity_id_index ON public.security_audit_events USING btree (entity_type, entity_id);


--
-- Name: specialities_faculty_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX specialities_faculty_id_index ON public.specialities USING btree (faculty_id);


--
-- Name: specialities_name_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX specialities_name_index ON public.specialities USING btree (name);


--
-- Name: student_group_semesters_semester_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX student_group_semesters_semester_id_index ON public.student_group_semesters USING btree (semester_id);


--
-- Name: student_groups_speciality_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX student_groups_speciality_id_index ON public.student_groups USING btree (speciality_id);


--
-- Name: study_load_requirements_activity_type_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX study_load_requirements_activity_type_id_index ON public.study_load_requirements USING btree (activity_type_id);


--
-- Name: study_load_requirements_stream_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX study_load_requirements_stream_id_index ON public.study_load_requirements USING btree (stream_id);


--
-- Name: teacher_on_kafedras_kafedra_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_on_kafedras_kafedra_id_index ON public.teacher_on_kafedras USING btree (kafedra_id);


--
-- Name: teacher_on_kafedras_teacher_id_kafedra_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_on_kafedras_teacher_id_kafedra_id_index ON public.teacher_on_kafedras USING btree (teacher_id, kafedra_id);


--
-- Name: teacher_schedule_wishes_load_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_schedule_wishes_load_idx ON public.teacher_schedule_wishes USING btree (load_requirement_id, semester_id, submitted_at);


--
-- Name: teacher_schedule_wishes_review_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_schedule_wishes_review_idx ON public.teacher_schedule_wishes USING btree (semester_id, status, submitted_at);


--
-- Name: teacher_schedule_wishes_teacher_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_schedule_wishes_teacher_idx ON public.teacher_schedule_wishes USING btree (teacher_id, semester_id, submitted_at);


--
-- Name: teacher_time_constraints_semester_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_time_constraints_semester_id_index ON public.teacher_time_constraints USING btree (semester_id);


--
-- Name: teacher_time_constraints_teacher_id_day_of_week_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_time_constraints_teacher_id_day_of_week_index ON public.teacher_time_constraints USING btree (teacher_id, day_of_week);


--
-- Name: teacher_time_constraints_time_slot_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_time_constraints_time_slot_id_index ON public.teacher_time_constraints USING btree (time_slot_id);


--
-- Name: teacher_time_constraints_week_type_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teacher_time_constraints_week_type_id_index ON public.teacher_time_constraints USING btree (week_type_id);


--
-- Name: teachers_academic_degree_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teachers_academic_degree_id_index ON public.teachers USING btree (academic_degree_id);


--
-- Name: teachers_academic_title_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teachers_academic_title_id_index ON public.teachers USING btree (academic_title_id);


--
-- Name: teachers_post_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teachers_post_id_index ON public.teachers USING btree (post_id);


--
-- Name: teaching_assignments_load_requirement_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teaching_assignments_load_requirement_id_index ON public.teaching_assignments USING btree (load_requirement_id);


--
-- Name: teaching_assignments_teacher_on_kafedra_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX teaching_assignments_teacher_on_kafedra_id_index ON public.teaching_assignments USING btree (teacher_on_kafedra_id);


--
-- Name: uq_floor_level; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_floor_level ON public.floors USING btree (level);


--
-- Name: uq_transition_group; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_transition_group ON public.vertical_transitions USING btree (floor_id, group_id, transition_type);


--
-- Name: uq_vertices_coord; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_vertices_coord ON public.vertices USING btree (coord_hash);


--
-- Name: ux_event_rooms_pair; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_event_rooms_pair ON public.event_rooms USING btree (event_id, room_id);


--
-- Name: ux_event_transfers_occurrence; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_event_transfers_occurrence ON public.event_transfers USING btree (schedule_event_id, original_date);


--
-- Name: ux_group_semester_periods; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_group_semester_periods ON public.student_group_semester_periods USING btree (student_group_semester_id, period_kind);


--
-- Name: ux_holidays_date; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_holidays_date ON public.holidays USING btree (holiday_date);


--
-- Name: ux_room_reservations_slot; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_room_reservations_slot ON public.room_reservations USING btree (room_id, reserved_date, time_slot_id) WHERE (status = 'active'::text);


--
-- Name: ux_weekday_transfers_global; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_weekday_transfers_global ON public.weekday_transfers USING btree (transfer_date) WHERE (student_group_id IS NULL);


--
-- Name: ux_weekday_transfers_group; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_weekday_transfers_group ON public.weekday_transfers USING btree (transfer_date, student_group_id) WHERE (student_group_id IS NOT NULL);


--
-- Name: vertical_transitions_floor_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vertical_transitions_floor_id_index ON public.vertical_transitions USING btree (floor_id);


--
-- Name: vertical_transitions_geom_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vertical_transitions_geom_index ON public.vertical_transitions USING gist (geom);


--
-- Name: vertical_transitions_group_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vertical_transitions_group_id_index ON public.vertical_transitions USING btree (group_id);


--
-- Name: vertices_floor_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vertices_floor_id_index ON public.vertices USING btree (floor_id);


--
-- Name: vertices_geom_2d_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vertices_geom_2d_index ON public.vertices USING gist (geom_2d);


--
-- Name: virtual_layers_floor_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX virtual_layers_floor_id_index ON public.virtual_layers USING btree (floor_id);


--
-- Name: virtual_layers_geom_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX virtual_layers_geom_index ON public.virtual_layers USING gist (geom);


--
-- Name: virtual_layers_layer_name_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX virtual_layers_layer_name_index ON public.virtual_layers USING btree (layer_name);


--
-- Name: virtual_layers_properties_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX virtual_layers_properties_index ON public.virtual_layers USING gin (properties);


--
-- Name: weekday_transfers_created_by_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX weekday_transfers_created_by_id_index ON public.weekday_transfers USING btree (created_by_id);


--
-- Name: weekday_transfers_student_group_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX weekday_transfers_student_group_id_index ON public.weekday_transfers USING btree (student_group_id);


--
-- Name: weekday_transfers_transfer_date_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX weekday_transfers_transfer_date_index ON public.weekday_transfers USING btree (transfer_date);


--
-- Name: account_permission_grants account_permission_grants_scope_exists; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER account_permission_grants_scope_exists BEFORE INSERT OR UPDATE ON public.account_permission_grants FOR EACH ROW EXECUTE FUNCTION public.validate_account_permission_grant_scope();


--
-- Name: activity_types activity_types_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER activity_types_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.activity_types FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: assignment_room_references assignment_room_references_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER assignment_room_references_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.assignment_room_references FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: audit_logs audit_logs_no_update; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_logs_no_update BEFORE DELETE OR UPDATE ON public.audit_logs FOR EACH ROW EXECUTE FUNCTION public.reject_audit_log_mutation();


--
-- Name: curriculum_streams curriculum_streams_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER curriculum_streams_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.curriculum_streams FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: event_rooms event_rooms_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER event_rooms_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.event_rooms FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: event_teachers event_teachers_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER event_teachers_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.event_teachers FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: event_transfers event_transfers_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER event_transfers_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.event_transfers FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: faculties faculties_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER faculties_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.faculties FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: holidays holidays_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER holidays_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.holidays FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: room_reservations room_reservations_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER room_reservations_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.room_reservations FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: rooms rooms_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rooms_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.rooms FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: schedule_events schedule_events_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER schedule_events_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.schedule_events FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: security_audit_events security_audit_events_no_update; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER security_audit_events_no_update BEFORE DELETE OR UPDATE ON public.security_audit_events FOR EACH ROW EXECUTE FUNCTION public.reject_audit_log_mutation();


--
-- Name: semesters semesters_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semesters_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.semesters FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: specialities specialities_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER specialities_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.specialities FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: student_group_semester_periods student_group_semester_periods_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER student_group_semester_periods_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.student_group_semester_periods FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: student_group_semesters student_group_semesters_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER student_group_semesters_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.student_group_semesters FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: student_groups student_groups_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER student_groups_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.student_groups FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: study_load_requirements study_load_requirements_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER study_load_requirements_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.study_load_requirements FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: subjects subjects_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER subjects_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.subjects FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: teacher_on_kafedras teacher_on_kafedras_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER teacher_on_kafedras_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.teacher_on_kafedras FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: teacher_schedule_wishes teacher_schedule_wishes_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER teacher_schedule_wishes_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.teacher_schedule_wishes FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: teacher_time_constraints teacher_time_constraints_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER teacher_time_constraints_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.teacher_time_constraints FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: teachers teachers_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER teachers_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.teachers FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: teaching_assignments teaching_assignments_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER teaching_assignments_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.teaching_assignments FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: time_slots time_slots_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER time_slots_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.time_slots FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: excel_files trg_excel_files_mv_refresh; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_excel_files_mv_refresh AFTER UPDATE ON public.excel_files FOR EACH ROW EXECUTE FUNCTION public.notify_mv_refresh();


--
-- Name: week_types week_types_preference_context_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER week_types_preference_context_lock BEFORE INSERT OR DELETE OR UPDATE ON public.week_types FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: weekday_transfers weekday_transfers_schedule_snapshot_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER weekday_transfers_schedule_snapshot_lock BEFORE INSERT OR DELETE OR UPDATE ON public.weekday_transfers FOR EACH STATEMENT EXECUTE FUNCTION public.lock_teacher_preference_context();


--
-- Name: account_permission_grants account_permission_grants_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account_permission_grants
    ADD CONSTRAINT account_permission_grants_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.accounts(id) ON DELETE CASCADE;


--
-- Name: account_scopes account_scopes_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account_scopes
    ADD CONSTRAINT account_scopes_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.accounts(id) ON DELETE CASCADE;


--
-- Name: account_scopes account_scopes_faculty_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account_scopes
    ADD CONSTRAINT account_scopes_faculty_id_fkey FOREIGN KEY (faculty_id) REFERENCES public.faculties(id) ON DELETE CASCADE;


--
-- Name: account_scopes account_scopes_kafedra_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account_scopes
    ADD CONSTRAINT account_scopes_kafedra_id_fkey FOREIGN KEY (kafedra_id) REFERENCES public.kafedras(id) ON DELETE CASCADE;


--
-- Name: accounts accounts_teacher_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.accounts
    ADD CONSTRAINT accounts_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES public.teachers(id) ON DELETE SET NULL;


--
-- Name: activity_type_period_rules activity_type_period_rules_activity_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_type_period_rules
    ADD CONSTRAINT activity_type_period_rules_activity_type_id_fkey FOREIGN KEY (activity_type_id) REFERENCES public.activity_types(id) ON DELETE CASCADE;


--
-- Name: assignment_room_references assignment_room_references_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assignment_room_references
    ADD CONSTRAINT assignment_room_references_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.rooms(id) ON DELETE CASCADE;


--
-- Name: assignment_room_references assignment_room_references_teaching_assignment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assignment_room_references
    ADD CONSTRAINT assignment_room_references_teaching_assignment_id_fkey FOREIGN KEY (teaching_assignment_id) REFERENCES public.teaching_assignments(id) ON DELETE CASCADE;


--
-- Name: buildings buildings_building_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buildings
    ADD CONSTRAINT buildings_building_type_id_fkey FOREIGN KEY (building_type_id) REFERENCES public.building_types(id) ON DELETE CASCADE;


--
-- Name: curriculum_streams curriculum_streams_group_semester_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_streams
    ADD CONSTRAINT curriculum_streams_group_semester_id_fkey FOREIGN KEY (group_semester_id) REFERENCES public.student_group_semesters(id) ON DELETE CASCADE;


--
-- Name: curriculum_streams curriculum_streams_kafedra_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_streams
    ADD CONSTRAINT curriculum_streams_kafedra_id_fkey FOREIGN KEY (kafedra_id) REFERENCES public.kafedras(id) ON DELETE CASCADE;


--
-- Name: curriculum_streams curriculum_streams_subject_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_streams
    ADD CONSTRAINT curriculum_streams_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES public.subjects(id) ON DELETE CASCADE;


--
-- Name: edges edges_floor_from_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.edges
    ADD CONSTRAINT edges_floor_from_id_fkey FOREIGN KEY (floor_from_id) REFERENCES public.floors(id) ON DELETE RESTRICT;


--
-- Name: edges edges_floor_to_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.edges
    ADD CONSTRAINT edges_floor_to_id_fkey FOREIGN KEY (floor_to_id) REFERENCES public.floors(id) ON DELETE RESTRICT;


--
-- Name: edges edges_source_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.edges
    ADD CONSTRAINT edges_source_fkey FOREIGN KEY (source) REFERENCES public.vertices(id) ON DELETE CASCADE;


--
-- Name: edges edges_target_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.edges
    ADD CONSTRAINT edges_target_fkey FOREIGN KEY (target) REFERENCES public.vertices(id) ON DELETE CASCADE;


--
-- Name: event_rooms event_rooms_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_rooms
    ADD CONSTRAINT event_rooms_event_id_fkey FOREIGN KEY (event_id) REFERENCES public.schedule_events(id) ON DELETE CASCADE;


--
-- Name: event_rooms event_rooms_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_rooms
    ADD CONSTRAINT event_rooms_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.rooms(id) ON DELETE RESTRICT;


--
-- Name: event_teachers event_teachers_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_teachers
    ADD CONSTRAINT event_teachers_event_id_fkey FOREIGN KEY (event_id) REFERENCES public.schedule_events(id) ON DELETE CASCADE;


--
-- Name: event_teachers event_teachers_teacher_on_kafedra_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_teachers
    ADD CONSTRAINT event_teachers_teacher_on_kafedra_id_fkey FOREIGN KEY (teacher_on_kafedra_id) REFERENCES public.teacher_on_kafedras(id) ON DELETE RESTRICT;


--
-- Name: event_transfers event_transfers_created_by_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_transfers
    ADD CONSTRAINT event_transfers_created_by_id_fkey FOREIGN KEY (created_by_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;


--
-- Name: event_transfers event_transfers_new_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_transfers
    ADD CONSTRAINT event_transfers_new_room_id_fkey FOREIGN KEY (new_room_id) REFERENCES public.rooms(id) ON DELETE RESTRICT;


--
-- Name: event_transfers event_transfers_new_time_slot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_transfers
    ADD CONSTRAINT event_transfers_new_time_slot_id_fkey FOREIGN KEY (new_time_slot_id) REFERENCES public.time_slots(id) ON DELETE RESTRICT;


--
-- Name: event_transfers event_transfers_schedule_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_transfers
    ADD CONSTRAINT event_transfers_schedule_event_id_fkey FOREIGN KEY (schedule_event_id) REFERENCES public.schedule_events(id) ON DELETE CASCADE;


--
-- Name: excel_files excel_files_semester_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_files
    ADD CONSTRAINT excel_files_semester_id_fkey FOREIGN KEY (semester_id) REFERENCES public.semesters(id) ON DELETE SET NULL;


--
-- Name: excel_files excel_files_uploaded_by_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_files
    ADD CONSTRAINT excel_files_uploaded_by_account_id_fkey FOREIGN KEY (uploaded_by_account_id) REFERENCES public.accounts(id) ON DELETE CASCADE;


--
-- Name: excel_processor_imported_load_state excel_processor_imported_load_state_requirement_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_imported_load_state
    ADD CONSTRAINT excel_processor_imported_load_state_requirement_id_fkey FOREIGN KEY (requirement_id) REFERENCES public.study_load_requirements(id) ON DELETE CASCADE;


--
-- Name: excel_processor_imported_room_availability_state excel_processor_imported_room_availability_availability_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_imported_room_availability_state
    ADD CONSTRAINT excel_processor_imported_room_availability_availability_id_fkey FOREIGN KEY (availability_id) REFERENCES public.room_avialabilities(id) ON DELETE CASCADE;


--
-- Name: excel_processor_legacy_student_groups excel_processor_legacy_student_groups_group_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_legacy_student_groups
    ADD CONSTRAINT excel_processor_legacy_student_groups_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.student_groups(id) ON DELETE SET NULL;


--
-- Name: excel_processor_pending_assignments excel_processor_pending_assignments_semester_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_pending_assignments
    ADD CONSTRAINT excel_processor_pending_assignments_semester_id_fkey FOREIGN KEY (semester_id) REFERENCES public.semesters(id) ON DELETE CASCADE;


--
-- Name: excel_processor_source_rows excel_processor_source_rows_file_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.excel_processor_source_rows
    ADD CONSTRAINT excel_processor_source_rows_file_id_fkey FOREIGN KEY (file_id) REFERENCES public.excel_processor_source_workbooks(file_id) ON DELETE CASCADE;


--
-- Name: floor_edge_collections floor_edge_collections_floor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.floor_edge_collections
    ADD CONSTRAINT floor_edge_collections_floor_id_fkey FOREIGN KEY (floor_id) REFERENCES public.floors(id) ON DELETE SET NULL;


--
-- Name: holidays holidays_created_by_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.holidays
    ADD CONSTRAINT holidays_created_by_id_fkey FOREIGN KEY (created_by_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;


--
-- Name: kafedras kafedras_faculty_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kafedras
    ADD CONSTRAINT kafedras_faculty_id_fkey FOREIGN KEY (faculty_id) REFERENCES public.faculties(id) ON DELETE CASCADE;


--
-- Name: map_buildings map_buildings_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_buildings
    ADD CONSTRAINT map_buildings_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.buildings(id) ON DELETE SET NULL;


--
-- Name: map_room_graph_links map_room_graph_links_map_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_room_graph_links
    ADD CONSTRAINT map_room_graph_links_map_room_id_fkey FOREIGN KEY (map_room_id) REFERENCES public.map_rooms(id) ON DELETE CASCADE;


--
-- Name: map_room_graph_links map_room_graph_links_vertex_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_room_graph_links
    ADD CONSTRAINT map_room_graph_links_vertex_id_fkey FOREIGN KEY (vertex_id) REFERENCES public.vertices(id) ON DELETE RESTRICT;


--
-- Name: map_rooms map_rooms_floor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_rooms
    ADD CONSTRAINT map_rooms_floor_id_fkey FOREIGN KEY (floor_id) REFERENCES public.floors(id) ON DELETE RESTRICT;


--
-- Name: map_rooms map_rooms_map_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_rooms
    ADD CONSTRAINT map_rooms_map_building_id_fkey FOREIGN KEY (map_building_id) REFERENCES public.map_buildings(id) ON DELETE CASCADE;


--
-- Name: map_rooms map_rooms_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.map_rooms
    ADD CONSTRAINT map_rooms_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.rooms(id) ON DELETE SET NULL;


--
-- Name: media_files media_files_uploaded_by_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.media_files
    ADD CONSTRAINT media_files_uploaded_by_account_id_fkey FOREIGN KEY (uploaded_by_account_id) REFERENCES public.accounts(id) ON DELETE CASCADE;


--
-- Name: notice_export_files notice_export_files_job_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notice_export_files
    ADD CONSTRAINT notice_export_files_job_id_fkey FOREIGN KEY (job_id) REFERENCES public.notice_export_jobs(id) ON DELETE CASCADE;


--
-- Name: notice_export_files notice_export_files_teacher_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notice_export_files
    ADD CONSTRAINT notice_export_files_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES public.teachers(id) ON DELETE RESTRICT;


--
-- Name: notice_export_jobs notice_export_jobs_requested_by_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notice_export_jobs
    ADD CONSTRAINT notice_export_jobs_requested_by_account_id_fkey FOREIGN KEY (requested_by_account_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;


--
-- Name: room_avialabilities room_avialabilities_aviability_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_avialabilities
    ADD CONSTRAINT room_avialabilities_aviability_type_id_fkey FOREIGN KEY (aviability_type_id) REFERENCES public.aviability_types(id) ON DELETE CASCADE;


--
-- Name: room_avialabilities room_avialabilities_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_avialabilities
    ADD CONSTRAINT room_avialabilities_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.rooms(id) ON DELETE CASCADE;


--
-- Name: room_reservations room_reservations_created_by_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_reservations
    ADD CONSTRAINT room_reservations_created_by_id_fkey FOREIGN KEY (created_by_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;


--
-- Name: room_reservations room_reservations_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_reservations
    ADD CONSTRAINT room_reservations_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.rooms(id) ON DELETE CASCADE;


--
-- Name: room_reservations room_reservations_teacher_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_reservations
    ADD CONSTRAINT room_reservations_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES public.teachers(id) ON DELETE CASCADE;


--
-- Name: room_reservations room_reservations_time_slot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_reservations
    ADD CONSTRAINT room_reservations_time_slot_id_fkey FOREIGN KEY (time_slot_id) REFERENCES public.time_slots(id) ON DELETE CASCADE;


--
-- Name: room_types room_types_activity_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_types
    ADD CONSTRAINT room_types_activity_type_id_fkey FOREIGN KEY (activity_type_id) REFERENCES public.activity_types(id) ON DELETE CASCADE;


--
-- Name: rooms rooms_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rooms
    ADD CONSTRAINT rooms_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.buildings(id) ON DELETE CASCADE;


--
-- Name: rooms rooms_room_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rooms
    ADD CONSTRAINT rooms_room_type_id_fkey FOREIGN KEY (room_type_id) REFERENCES public.room_types(id) ON DELETE CASCADE;


--
-- Name: schedule_events schedule_events_load_requirement_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_events
    ADD CONSTRAINT schedule_events_load_requirement_id_fkey FOREIGN KEY (load_requirement_id) REFERENCES public.study_load_requirements(id) ON DELETE CASCADE;


--
-- Name: schedule_events schedule_events_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_events
    ADD CONSTRAINT schedule_events_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.rooms(id) ON DELETE CASCADE;


--
-- Name: schedule_events schedule_events_time_slot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_events
    ADD CONSTRAINT schedule_events_time_slot_id_fkey FOREIGN KEY (time_slot_id) REFERENCES public.time_slots(id) ON DELETE CASCADE;


--
-- Name: schedule_events schedule_events_week_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_events
    ADD CONSTRAINT schedule_events_week_type_id_fkey FOREIGN KEY (week_type_id) REFERENCES public.week_types(id) ON DELETE CASCADE;


--
-- Name: schedule_generation_runs schedule_generation_runs_faculty_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_generation_runs
    ADD CONSTRAINT schedule_generation_runs_faculty_id_fkey FOREIGN KEY (faculty_id) REFERENCES public.faculties(id) ON DELETE RESTRICT;


--
-- Name: schedule_generation_runs schedule_generation_runs_requested_by_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_generation_runs
    ADD CONSTRAINT schedule_generation_runs_requested_by_account_id_fkey FOREIGN KEY (requested_by_account_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;


--
-- Name: schedule_generation_runs schedule_generation_runs_semester_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_generation_runs
    ADD CONSTRAINT schedule_generation_runs_semester_id_fkey FOREIGN KEY (semester_id) REFERENCES public.semesters(id) ON DELETE RESTRICT;


--
-- Name: specialities specialities_faculty_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.specialities
    ADD CONSTRAINT specialities_faculty_id_fkey FOREIGN KEY (faculty_id) REFERENCES public.faculties(id) ON DELETE CASCADE;


--
-- Name: student_group_semester_periods student_group_semester_periods_student_group_semester_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.student_group_semester_periods
    ADD CONSTRAINT student_group_semester_periods_student_group_semester_id_fkey FOREIGN KEY (student_group_semester_id) REFERENCES public.student_group_semesters(id) ON DELETE CASCADE;


--
-- Name: student_group_semesters student_group_semesters_group_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.student_group_semesters
    ADD CONSTRAINT student_group_semesters_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.student_groups(id) ON DELETE RESTRICT;


--
-- Name: student_group_semesters student_group_semesters_semester_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.student_group_semesters
    ADD CONSTRAINT student_group_semesters_semester_id_fkey FOREIGN KEY (semester_id) REFERENCES public.semesters(id) ON DELETE CASCADE;


--
-- Name: student_groups student_groups_speciality_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.student_groups
    ADD CONSTRAINT student_groups_speciality_id_fkey FOREIGN KEY (speciality_id) REFERENCES public.specialities(id) ON DELETE CASCADE;


--
-- Name: study_load_requirements study_load_requirements_activity_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_load_requirements
    ADD CONSTRAINT study_load_requirements_activity_type_id_fkey FOREIGN KEY (activity_type_id) REFERENCES public.activity_types(id) ON DELETE CASCADE;


--
-- Name: study_load_requirements study_load_requirements_stream_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_load_requirements
    ADD CONSTRAINT study_load_requirements_stream_id_fkey FOREIGN KEY (stream_id) REFERENCES public.curriculum_streams(id) ON DELETE CASCADE;


--
-- Name: teacher_on_kafedras teacher_on_kafedras_kafedra_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_on_kafedras
    ADD CONSTRAINT teacher_on_kafedras_kafedra_id_fkey FOREIGN KEY (kafedra_id) REFERENCES public.kafedras(id) ON DELETE CASCADE;


--
-- Name: teacher_on_kafedras teacher_on_kafedras_teacher_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_on_kafedras
    ADD CONSTRAINT teacher_on_kafedras_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES public.teachers(id) ON DELETE CASCADE;


--
-- Name: teacher_schedule_wishes teacher_schedule_wishes_load_requirement_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_schedule_wishes
    ADD CONSTRAINT teacher_schedule_wishes_load_requirement_id_fkey FOREIGN KEY (load_requirement_id) REFERENCES public.study_load_requirements(id) ON DELETE RESTRICT;


--
-- Name: teacher_schedule_wishes teacher_schedule_wishes_reviewed_by_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_schedule_wishes
    ADD CONSTRAINT teacher_schedule_wishes_reviewed_by_account_id_fkey FOREIGN KEY (reviewed_by_account_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;


--
-- Name: teacher_schedule_wishes teacher_schedule_wishes_semester_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_schedule_wishes
    ADD CONSTRAINT teacher_schedule_wishes_semester_id_fkey FOREIGN KEY (semester_id) REFERENCES public.semesters(id) ON DELETE RESTRICT;


--
-- Name: teacher_schedule_wishes teacher_schedule_wishes_submitted_by_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_schedule_wishes
    ADD CONSTRAINT teacher_schedule_wishes_submitted_by_account_id_fkey FOREIGN KEY (submitted_by_account_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;


--
-- Name: teacher_schedule_wishes teacher_schedule_wishes_teacher_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_schedule_wishes
    ADD CONSTRAINT teacher_schedule_wishes_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES public.teachers(id) ON DELETE RESTRICT;


--
-- Name: teacher_time_constraints teacher_time_constraints_semester_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_time_constraints
    ADD CONSTRAINT teacher_time_constraints_semester_id_fkey FOREIGN KEY (semester_id) REFERENCES public.semesters(id) ON DELETE CASCADE;


--
-- Name: teacher_time_constraints teacher_time_constraints_teacher_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_time_constraints
    ADD CONSTRAINT teacher_time_constraints_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES public.teachers(id) ON DELETE CASCADE;


--
-- Name: teacher_time_constraints teacher_time_constraints_time_slot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_time_constraints
    ADD CONSTRAINT teacher_time_constraints_time_slot_id_fkey FOREIGN KEY (time_slot_id) REFERENCES public.time_slots(id) ON DELETE CASCADE;


--
-- Name: teacher_time_constraints teacher_time_constraints_week_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teacher_time_constraints
    ADD CONSTRAINT teacher_time_constraints_week_type_id_fkey FOREIGN KEY (week_type_id) REFERENCES public.week_types(id) ON DELETE CASCADE;


--
-- Name: teachers teachers_academic_degree_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teachers
    ADD CONSTRAINT teachers_academic_degree_id_fkey FOREIGN KEY (academic_degree_id) REFERENCES public.academic_degrees(id) ON DELETE CASCADE;


--
-- Name: teachers teachers_academic_title_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teachers
    ADD CONSTRAINT teachers_academic_title_id_fkey FOREIGN KEY (academic_title_id) REFERENCES public.academic_titles(id) ON DELETE CASCADE;


--
-- Name: teachers teachers_post_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teachers
    ADD CONSTRAINT teachers_post_id_fkey FOREIGN KEY (post_id) REFERENCES public.posts(id) ON DELETE CASCADE;


--
-- Name: teaching_assignments teaching_assignments_load_requirement_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teaching_assignments
    ADD CONSTRAINT teaching_assignments_load_requirement_id_fkey FOREIGN KEY (load_requirement_id) REFERENCES public.study_load_requirements(id) ON DELETE CASCADE;


--
-- Name: teaching_assignments teaching_assignments_teacher_on_kafedra_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.teaching_assignments
    ADD CONSTRAINT teaching_assignments_teacher_on_kafedra_id_fkey FOREIGN KEY (teacher_on_kafedra_id) REFERENCES public.teacher_on_kafedras(id) ON DELETE RESTRICT;


--
-- Name: vertical_transitions vertical_transitions_floor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vertical_transitions
    ADD CONSTRAINT vertical_transitions_floor_id_fkey FOREIGN KEY (floor_id) REFERENCES public.floors(id) ON DELETE RESTRICT;


--
-- Name: vertices vertices_floor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vertices
    ADD CONSTRAINT vertices_floor_id_fkey FOREIGN KEY (floor_id) REFERENCES public.floors(id) ON DELETE RESTRICT;


--
-- Name: virtual_layers virtual_layers_floor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.virtual_layers
    ADD CONSTRAINT virtual_layers_floor_id_fkey FOREIGN KEY (floor_id) REFERENCES public.floors(id) ON DELETE SET NULL;


--
-- Name: weekday_transfers weekday_transfers_created_by_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.weekday_transfers
    ADD CONSTRAINT weekday_transfers_created_by_id_fkey FOREIGN KEY (created_by_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;


--
-- Name: weekday_transfers weekday_transfers_student_group_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.weekday_transfers
    ADD CONSTRAINT weekday_transfers_student_group_id_fkey FOREIGN KEY (student_group_id) REFERENCES public.student_groups(id) ON DELETE RESTRICT;


--
-- PostgreSQL database dump complete
--


SET search_path TO "$user", public;

INSERT INTO schema_migrations (filename) VALUES
('20260215135027_create_excel_files.rb'),
('20260307160035_activity_types.rb'),
('20260307160139_room_types.rb'),
('20260307160152_building_types.rb'),
('20260307160204_buildings.rb'),
('20260307160212_rooms.rb'),
('20260307160330_aviability_types.rb'),
('20260307160344_room_avialabilities.rb'),
('20260307162050_faculties.rb'),
('20260307162102_kafedras.rb'),
('20260307162120_sudent_groups.rb'),
('20260307162130_subjects.rb'),
('20260307162157_posts.rb'),
('20260307162158_academic_titles.rb'),
('20260307162229_academic_degrees.rb'),
('20260307162412_teachers.rb'),
('20260307162419_week_types.rb'),
('20260307162429_time_slots.rb'),
('20260307162559_report_types.rb'),
('20260307162613_reporting_types.rb'),
('20260307162652_curriculum_streams.rb'),
('20260307162710_study_load_requirements.rb'),
('20260307162751_teaching_assignments.rb'),
('20260307162832_schedule_events.rb'),
('20260309205250_teacher_on_kafedras.rb'),
('20260309205411_delete_kafedra_id_from_teachers.rb'),
('20260309205620_delete_foreign_key_teacher_id_from_teaching_assignments.rb'),
('20260309205634_add_foreign_key_teacher_id_from_teaching_assignments.rb'),
('20260309213248_delete_hours_and_reporting_types_from_study_load_requirements.rb'),
('20260309213328_delete_reporting_types_table.rb'),
('20260309213338_delete_report_types_table.rb'),
('20260316220619_add_course_to_curriculum_streams.rb'),
('20260323195818_rename_split_strategy_on_load_requirement.rb'),
('20260401232724_add_extensions.rb'),
('20260401232735_create_gis_tables.rb'),
('20260401232744_create_gis_functions.rb'),
('20260408204205_add_day_of_week_to_scehdule_events.rb'),
('20260408215037_add_index_to_schedule_events.rb'),
('20260415143839_event_teachers.rb'),
('20260415145331_assignment_room_references.rb'),
('20260524110804_add_hours_assigned_into_study_load_requirements.rb'),
('20260524110838_delete_hours_assigned_from_teaching_assignments.rb'),
('20260524113331_teacher_time_constraints.rb'),
('20260524114500_specialities.rb'),
('20260524114817_delete_name_and_faculty_from_student_groups.rb'),
('20260524115043_add_speciality_into_student_groups.rb'),
('20260524212416_add_year_into_curriculum_streams.rb'),
('20260529000824_semesters.rb'),
('20260529001056_delete_year_and_semester_from_curriculum_streams.rb'),
('20260529001149_add_semester_reference_to_assignment_room_refences.rb'),
('20260529001204_add_semester_reference_to_curriculum_streams.rb'),
('20260608221402_delete_year_from_semesters.rb'),
('20260608221606_add_start_and_end_years_into_semesters.rb'),
('20260609012145_add_semester_to_teacher_time_constraint.rb'),
('20260609121402_delete_student_now_column_from_student_groups.rb'),
('20260611220118_student_group_semesters.rb'),
('20260611220150_curriculum_stream_now_link_on_student_group_semester.rb'),
('20260611220331_delete_semester_from_assignment_room_references.rb'),
('20260611220414_delete_semester_from_curriculum_stream.rb'),
('20260613090001_create_accounts.rb'),
('20260613090002_create_account_scopes.rb'),
('20260614000001_create_event_outbox.rb'),
('20260616181614_add_unique_index_to_semesters.rb'),
('20260616182655_add_unique_index_to_student_group_semesters.rb'),
('20260616183757_add_trigram_search_indexes.rb'),
('20260616190001_create_materialized_views.rb'),
('20260616190002_add_semester_id_to_excel_files.rb'),
('20260620000001_add_teacher_link_and_password_policy_to_accounts.rb'),
('20260621000001_create_media_files.rb'),
('20260628000001_add_sanitization_state_to_media_files.rb'),
('20260710120001_create_audit_logs.rb'),
('20260710120002_create_room_reservations.rb'),
('20260710120003_create_holidays.rb'),
('20260710120004_create_weekday_transfers.rb'),
('20260710120005_create_event_transfers.rb'),
('20260710120006_create_student_group_semester_periods.rb'),
('20260711130001_add_uploaded_by_account_id_to_excel_files.rb'),
('20260711130002_add_missing_fk_indexes.rb'),
('20260728120001_widen_group_period_kinds.rb'),
('20260728120002_add_specific_date_to_schedule_events.rb'),
('20260731120001_create_event_rooms.rb'),
('20260801120001_period_week_types.rb'),
('20260805130000_schedule_events_optional_room_and_batch.rb'),
('20260906195000_harden_teacher_time_constraints.rb'),
('20260907095000_harden_teacher_kafedra_memberships.rb'),
('20260912122000_add_event_outbox_lease_index.rb'),
('20260912130000_create_event_consumptions.rb'),
('20260919000000_add_original_filename_to_excel_files.rb'),
('20260919130000_create_activity_type_period_rules.rb'),
('20260919140000_create_notice_export_jobs.rb'),
('20260929130000_create_schedule_generation_runs.rb'),
('20260929143000_create_teacher_schedule_wishes.rb'),
('20260929150000_add_schedule_generation_publication_time.rb'),
('20260929160000_add_schedule_generation_progress_token_digest.rb'),
('20260929170000_add_capacity_to_rooms.rb'),
('20260929180000_add_new_subgroup_number_to_event_transfers.rb'),
('20260929190000_lock_teacher_preference_context.rb'),
('20260929200000_lock_preference_context_before_statement.rb'),
('20260929210000_add_teacher_wish_context_fingerprint.rb'),
('20260929220000_lock_schedule_snapshot_inputs.rb'),
('20260929230000_lock_speciality_snapshot_input.rb'),
('20260930110000_restrict_student_group_dependency_deletes.rb'),
('20261001120000_scope_teacher_schedule_wishes_to_load.rb'),
('20261105120000_add_group_funding_basis.rb'),
('20261126120000_create_week_parity_overrides.rb'),
('20261130120000_create_week_parity_anchors.rb'),
('20261201120000_add_cancelled_destination_to_event_transfers.rb'),
('20261201130000_add_holiday_makeup_date.rb'),
('20261201140000_add_dated_assignment_overrides.rb'),
('20261203120000_allow_empty_transfer_teachers.rb'),
('20261203150000_add_account_roles.rb'),
('20261203160000_add_scoped_permission_grants.rb'),
('20261204120000_add_account_session_version.rb'),
('20261204130000_fix_excel_file_timestamp_defaults.rb');
