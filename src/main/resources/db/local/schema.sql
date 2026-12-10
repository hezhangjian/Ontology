-- Local H2 schema based on db/migration/V1__schema_baseline.sql.
-- Keep table definitions and integrity constraints aligned with the PostgreSQL migrations.
-- H2 uses ARRAY, INTERVAL, and FORMAT JSON syntax; the active-pipeline unique index uses a generated column.
-- PostgreSQL dump settings, seed data, and performance-only indexes are intentionally omitted.

CREATE SCHEMA IF NOT EXISTS control;

CREATE SCHEMA IF NOT EXISTS instance;

CREATE TABLE IF NOT EXISTS control.action_executions (
    id uuid NOT NULL,
    preview_id uuid NOT NULL,
    action_id uuid NOT NULL,
    idempotency_key character varying(240) NOT NULL,
    correlation_id character varying(240) NOT NULL,
    status character varying(24) NOT NULL,
    safe_error character varying(1000),
    submitted_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    ontology_id uuid NOT NULL,
    action_version integer DEFAULT 1 NOT NULL,
    trace_id character varying(240) NOT NULL,
    CONSTRAINT action_executions_status_check CHECK (((status)::text = ANY (ARRAY[('PENDING_APPROVAL'::character varying)::text, ('SUBMITTED'::character varying)::text, ('PROJECTING'::character varying)::text, ('SUCCEEDED'::character varying)::text, ('DEGRADED'::character varying)::text, ('FAILED'::character varying)::text, ('REJECTED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.action_mutation_outbox (
    id uuid NOT NULL,
    execution_id uuid NOT NULL,
    payload jsonb NOT NULL,
    status character varying(16) DEFAULT 'PENDING'::character varying NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    next_attempt_at timestamp with time zone DEFAULT now() NOT NULL,
    last_error character varying(1000),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    published_at timestamp with time zone,
    CONSTRAINT action_mutation_outbox_status_check CHECK (((status)::text = ANY (ARRAY[('PENDING'::character varying)::text, ('PUBLISHED'::character varying)::text, ('FAILED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.action_parameters (
    id uuid NOT NULL,
    action_version_id uuid NOT NULL,
    api_name character varying(160) NOT NULL,
    display_name character varying(240) NOT NULL,
    value_type character varying(48) NOT NULL,
    required boolean DEFAULT false NOT NULL,
    sensitive boolean DEFAULT false NOT NULL,
    default_value jsonb
);

CREATE TABLE IF NOT EXISTS control.action_previews (
    id uuid NOT NULL,
    action_id uuid NOT NULL,
    action_version integer NOT NULL,
    object_id character varying(512),
    expected_version bigint,
    parameters jsonb DEFAULT '{}' FORMAT JSON NOT NULL,
    edits jsonb NOT NULL,
    token_hash character varying(64) NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    consumed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    ontology_id uuid NOT NULL
);

CREATE TABLE IF NOT EXISTS control.action_type_versions (
    version_id uuid NOT NULL,
    resource_id uuid NOT NULL,
    operation character varying(24) NOT NULL,
    rules jsonb DEFAULT '[]' FORMAT JSON NOT NULL,
    CONSTRAINT action_type_versions_operation_check CHECK (((operation)::text = ANY (ARRAY[('CLEAR_OVERRIDES'::character varying)::text, ('CREATE'::character varying)::text, ('DELETE'::character varying)::text, ('LINK'::character varying)::text, ('UNLINK'::character varying)::text, ('UPDATE'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.action_types (
    resource_id uuid NOT NULL,
    target_object_type_id uuid NOT NULL
);

CREATE TABLE IF NOT EXISTS control.agent_conversations (
    id uuid NOT NULL,
    ontology_id uuid NOT NULL,
    title character varying(240) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.agent_messages (
    id uuid NOT NULL,
    conversation_id uuid NOT NULL,
    role character varying(16) NOT NULL,
    content text NOT NULL,
    tools text DEFAULT '[]'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT agent_messages_role_check CHECK (((role)::text = ANY (ARRAY[('assistant'::character varying)::text, ('user'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.connection_secrets (
    id uuid NOT NULL,
    name character varying(160) NOT NULL,
    provider character varying(16) NOT NULL,
    ciphertext bytea,
    nonce bytea,
    algorithm character varying(32) DEFAULT 'AES-256-GCM'::character varying NOT NULL,
    key_version integer DEFAULT 1 NOT NULL,
    file_references jsonb,
    credential_type character varying(40) NOT NULL,
    created_by character varying(160) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    rotated_at timestamp with time zone,
    revoked_at timestamp with time zone,
    CONSTRAINT connection_secrets_check CHECK (((((provider)::text = 'MANAGED'::text) AND (ciphertext IS NOT NULL) AND (nonce IS NOT NULL) AND (file_references IS NULL)) OR (((provider)::text = 'FILE'::text) AND (ciphertext IS NULL) AND (nonce IS NULL) AND (file_references IS NOT NULL)))),
    CONSTRAINT connection_secrets_provider_check CHECK (((provider)::text = ANY (ARRAY[('MANAGED'::character varying)::text, ('FILE'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_data_sources (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    draft_id uuid,
    version_id uuid,
    stable_id uuid NOT NULL,
    name character varying(160) NOT NULL,
    source_kind character varying(24) NOT NULL,
    object_type_id uuid,
    reference_id uuid,
    reference_version integer,
    query_ast jsonb DEFAULT '{}' FORMAT JSON NOT NULL,
    dataset_id uuid,
    CONSTRAINT dashboard_data_sources_check CHECK (((draft_id IS NULL) <> (version_id IS NULL))),
    CONSTRAINT dashboard_data_sources_source_kind_check CHECK (((source_kind)::text = ANY (ARRAY[('DATASET'::character varying)::text, ('FUNCTION'::character varying)::text, ('OBJECT_SET'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_dependencies (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    version_id uuid NOT NULL,
    dependency_kind character varying(24) NOT NULL,
    resource_id uuid NOT NULL,
    resource_version integer,
    required boolean DEFAULT true NOT NULL,
    health_status character varying(16) NOT NULL,
    CONSTRAINT dashboard_dependencies_health_status_check CHECK (((health_status)::text = ANY (ARRAY[('HEALTHY'::character varying)::text, ('WARNING'::character varying)::text, ('ERROR'::character varying)::text, ('UNKNOWN'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_drafts (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    base_version_id uuid,
    definition jsonb NOT NULL,
    schema_version integer NOT NULL,
    etag bigint DEFAULT 1 NOT NULL,
    status character varying(24) NOT NULL,
    updated_by character varying(240) NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT dashboard_drafts_status_check CHECK (((status)::text = ANY (ARRAY[('DRAFT'::character varying)::text, ('VALIDATING'::character varying)::text, ('READY'::character varying)::text, ('VALIDATION_FAILED'::character varying)::text, ('PUBLISH_FAILED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_edit_locks (
    dashboard_id uuid NOT NULL,
    holder_id character varying(240) NOT NULL,
    holder_name character varying(240) NOT NULL,
    lease_token uuid NOT NULL,
    acquired_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone NOT NULL
);

CREATE TABLE IF NOT EXISTS control.dashboard_favorites (
    dashboard_id uuid NOT NULL,
    user_id character varying(240) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.dashboard_filter_bindings (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    draft_id uuid,
    version_id uuid,
    filter_stable_id uuid NOT NULL,
    data_source_stable_id uuid NOT NULL,
    property_id uuid NOT NULL,
    operator character varying(32) NOT NULL,
    CONSTRAINT dashboard_filter_bindings_check CHECK (((draft_id IS NULL) <> (version_id IS NULL)))
);

CREATE TABLE IF NOT EXISTS control.dashboard_filter_variables (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    draft_id uuid,
    version_id uuid,
    stable_id uuid NOT NULL,
    name character varying(160) NOT NULL,
    value_type character varying(24) NOT NULL,
    control_type character varying(24) NOT NULL,
    scope character varying(16) NOT NULL,
    scope_id uuid,
    default_value jsonb,
    required boolean DEFAULT false NOT NULL,
    allow_empty boolean DEFAULT true NOT NULL,
    sensitive boolean DEFAULT false NOT NULL,
    apply_mode character varying(16) NOT NULL,
    CONSTRAINT dashboard_filter_variables_apply_mode_check CHECK (((apply_mode)::text = ANY (ARRAY[('AUTO'::character varying)::text, ('MANUAL'::character varying)::text, ('DEFERRED'::character varying)::text]))),
    CONSTRAINT dashboard_filter_variables_check CHECK (((draft_id IS NULL) <> (version_id IS NULL))),
    CONSTRAINT dashboard_filter_variables_scope_check CHECK (((scope)::text = ANY (ARRAY[('GLOBAL'::character varying)::text, ('PAGE'::character varying)::text, ('WIDGET'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_health_issues (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    version_id uuid,
    page_stable_id uuid,
    widget_stable_id uuid,
    data_source_stable_id uuid,
    severity character varying(16) NOT NULL,
    issue_code character varying(80) NOT NULL,
    summary character varying(1000) NOT NULL,
    status character varying(16) NOT NULL,
    detected_at timestamp with time zone DEFAULT now() NOT NULL,
    resolved_at timestamp with time zone,
    CONSTRAINT dashboard_health_issues_severity_check CHECK (((severity)::text = ANY (ARRAY[('WARNING'::character varying)::text, ('ERROR'::character varying)::text, ('UNKNOWN'::character varying)::text]))),
    CONSTRAINT dashboard_health_issues_status_check CHECK (((status)::text = ANY (ARRAY[('OPEN'::character varying)::text, ('RESOLVED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_pages (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    draft_id uuid,
    version_id uuid,
    stable_id uuid NOT NULL,
    name character varying(160) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    page_order integer NOT NULL,
    CONSTRAINT dashboard_pages_check CHECK (((draft_id IS NULL) <> (version_id IS NULL)))
);

CREATE TABLE IF NOT EXISTS control.dashboard_permissions (
    dashboard_id uuid NOT NULL,
    subject_type character varying(16) NOT NULL,
    subject_id character varying(240) NOT NULL,
    permission_role character varying(16) NOT NULL,
    granted_by character varying(240) NOT NULL,
    granted_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT dashboard_permissions_permission_role_check CHECK (((permission_role)::text = ANY (ARRAY[('VIEWER'::character varying)::text, ('EDITOR'::character varying)::text, ('OWNER'::character varying)::text]))),
    CONSTRAINT dashboard_permissions_subject_type_check CHECK (((subject_type)::text = ANY (ARRAY[('USER'::character varying)::text, ('GROUP'::character varying)::text, ('TEAM'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_query_plans (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    version_id uuid NOT NULL,
    plan_hash character varying(64) NOT NULL,
    definition_hash character varying(64) NOT NULL,
    estimated_cost integer NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.dashboard_query_runs (
    id uuid NOT NULL,
    plan_id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    version_id uuid NOT NULL,
    actor_id character varying(240) NOT NULL,
    page_id uuid NOT NULL,
    refresh_id uuid NOT NULL,
    security_context_hash character varying(64) NOT NULL,
    filter_hash character varying(64) NOT NULL,
    status character varying(24) NOT NULL,
    widget_count integer NOT NULL,
    succeeded_count integer DEFAULT 0 NOT NULL,
    failed_count integer DEFAULT 0 NOT NULL,
    cache_hit_count integer DEFAULT 0 NOT NULL,
    duration_ms bigint,
    watermark timestamp with time zone,
    correlation_id uuid NOT NULL,
    safe_error character varying(1000),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    CONSTRAINT dashboard_query_runs_status_check CHECK (((status)::text = ANY (ARRAY[('RUNNING'::character varying)::text, ('SUCCEEDED'::character varying)::text, ('PARTIAL'::character varying)::text, ('FAILED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_versions (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    version integer NOT NULL,
    definition jsonb NOT NULL,
    schema_version integer NOT NULL,
    query_plan_hash character varying(64) NOT NULL,
    published_by character varying(240) NOT NULL,
    published_by_name character varying(240) NOT NULL,
    release_notes text DEFAULT ''::text NOT NULL,
    health_status character varying(16) NOT NULL,
    published_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT dashboard_versions_health_status_check CHECK (((health_status)::text = ANY (ARRAY[('HEALTHY'::character varying)::text, ('WARNING'::character varying)::text, ('ERROR'::character varying)::text, ('UNKNOWN'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboard_widgets (
    id uuid NOT NULL,
    dashboard_id uuid NOT NULL,
    draft_id uuid,
    version_id uuid,
    stable_id uuid NOT NULL,
    page_stable_id uuid NOT NULL,
    data_source_stable_id uuid,
    widget_type character varying(24) NOT NULL,
    title character varying(240) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    layout jsonb NOT NULL,
    config jsonb DEFAULT '{}' FORMAT JSON NOT NULL,
    interaction jsonb DEFAULT '{}' FORMAT JSON NOT NULL,
    CONSTRAINT dashboard_widgets_check CHECK (((draft_id IS NULL) <> (version_id IS NULL))),
    CONSTRAINT dashboard_widgets_widget_type_check CHECK (((widget_type)::text = ANY (ARRAY[('METRIC'::character varying)::text, ('LINE'::character varying)::text, ('AREA'::character varying)::text, ('BAR'::character varying)::text, ('STACKED_BAR'::character varying)::text, ('PIE'::character varying)::text, ('DONUT'::character varying)::text, ('SCATTER'::character varying)::text, ('OBJECT_TABLE'::character varying)::text, ('PIVOT'::character varying)::text, ('MARKDOWN'::character varying)::text, ('FILTER'::character varying)::text, ('SECTION'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dashboards (
    id uuid NOT NULL,
    name character varying(240) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    owner_id character varying(240) NOT NULL,
    owner_name character varying(240) NOT NULL,
    visibility character varying(24) NOT NULL,
    lifecycle character varying(24) NOT NULL,
    refresh_policy character varying(16) NOT NULL,
    tags text ARRAY DEFAULT ARRAY[] NOT NULL,
    current_version_id uuid,
    active_draft_id uuid,
    etag bigint DEFAULT 1 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    last_published_at timestamp with time zone,
    archived_at timestamp with time zone,
    ontology_id uuid NOT NULL,
    CONSTRAINT dashboards_lifecycle_check CHECK (((lifecycle)::text = ANY (ARRAY[('DRAFT'::character varying)::text, ('VALIDATING'::character varying)::text, ('READY'::character varying)::text, ('PUBLISHING'::character varying)::text, ('PUBLISHED'::character varying)::text, ('VALIDATION_FAILED'::character varying)::text, ('PUBLISH_FAILED'::character varying)::text, ('ARCHIVED'::character varying)::text]))),
    CONSTRAINT dashboards_refresh_policy_check CHECK (((refresh_policy)::text = ANY (ARRAY[('MANUAL'::character varying)::text, ('OFF'::character varying)::text, ('1_MIN'::character varying)::text, ('5_MIN'::character varying)::text, ('15_MIN'::character varying)::text, ('60_MIN'::character varying)::text]))),
    CONSTRAINT dashboards_visibility_check CHECK (((visibility)::text = ANY (ARRAY[('PRIVATE'::character varying)::text, ('USERS'::character varying)::text, ('GROUPS'::character varying)::text, ('TEAM'::character varying)::text, ('ORGANIZATION'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.data_source_asset_fields (
    id uuid NOT NULL,
    asset_id uuid NOT NULL,
    ordinal integer NOT NULL,
    name character varying(320) NOT NULL,
    inferred_type character varying(64) NOT NULL,
    original_type character varying(160),
    nullable boolean NOT NULL,
    sensitive boolean DEFAULT false NOT NULL,
    primary_key_candidate boolean DEFAULT false NOT NULL,
    sample_value_masked character varying(320)
);

CREATE TABLE IF NOT EXISTS control.data_source_assets (
    id uuid NOT NULL,
    data_source_id uuid NOT NULL,
    stable_key character varying(768) NOT NULL,
    name character varying(320) NOT NULL,
    full_path character varying(1000) NOT NULL,
    parent_path character varying(1000),
    asset_type character varying(24) NOT NULL,
    status character varying(24) DEFAULT 'AVAILABLE'::character varying NOT NULL,
    schema_status character varying(24) DEFAULT 'UNKNOWN'::character varying NOT NULL,
    schema_hash character varying(64),
    schema_version integer DEFAULT 0 NOT NULL,
    size_bytes bigint,
    estimated_rows bigint,
    partition_count integer,
    permission_status character varying(24) DEFAULT 'METADATA_ONLY'::character varying NOT NULL,
    discovered_at timestamp with time zone DEFAULT now() NOT NULL,
    unavailable_at timestamp with time zone,
    CONSTRAINT data_source_assets_asset_type_check CHECK (((asset_type)::text = ANY (ARRAY[('BUCKET'::character varying)::text, ('PREFIX'::character varying)::text, ('FILE'::character varying)::text, ('DATABASE'::character varying)::text, ('SCHEMA'::character varying)::text, ('TABLE'::character varying)::text, ('VIEW'::character varying)::text, ('CLUSTER'::character varying)::text, ('TOPIC'::character varying)::text]))),
    CONSTRAINT data_source_assets_permission_status_check CHECK (((permission_status)::text = ANY (ARRAY[('READABLE'::character varying)::text, ('METADATA_ONLY'::character varying)::text, ('DENIED'::character varying)::text]))),
    CONSTRAINT data_source_assets_schema_status_check CHECK (((schema_status)::text = ANY (ARRAY[('UNKNOWN'::character varying)::text, ('READY'::character varying)::text, ('CHANGED'::character varying)::text, ('ERROR'::character varying)::text]))),
    CONSTRAINT data_source_assets_status_check CHECK (((status)::text = ANY (ARRAY[('AVAILABLE'::character varying)::text, ('NEW'::character varying)::text, ('UNAVAILABLE'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.data_source_discovery_runs (
    id uuid NOT NULL,
    data_source_id uuid NOT NULL,
    status character varying(24) NOT NULL,
    discovered_count integer DEFAULT 0 NOT NULL,
    requested_by character varying(160) NOT NULL,
    diagnostic jsonb,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    CONSTRAINT data_source_discovery_runs_status_check CHECK (((status)::text = ANY (ARRAY[('RUNNING'::character varying)::text, ('SUCCEEDED'::character varying)::text, ('PARTIAL'::character varying)::text, ('FAILED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.data_source_test_results (
    id uuid NOT NULL,
    data_source_id uuid NOT NULL,
    request_id uuid NOT NULL,
    tested_by character varying(160) NOT NULL,
    config_fingerprint character varying(64) NOT NULL,
    status character varying(32) NOT NULL,
    stages jsonb NOT NULL,
    discovered_summary jsonb DEFAULT '{}' FORMAT JSON NOT NULL,
    tested_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT data_source_test_results_status_check CHECK (((status)::text = ANY (ARRAY[('HEALTHY'::character varying)::text, ('HEALTHY_RESTRICTED'::character varying)::text, ('ERROR'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.data_sources (
    id uuid NOT NULL,
    name character varying(160) NOT NULL,
    normalized_name character varying(160) NOT NULL,
    description character varying(1000),
    source_type character varying(32) NOT NULL,
    owner_id character varying(160) NOT NULL,
    owner_name character varying(240) NOT NULL,
    tags text ARRAY DEFAULT ARRAY[] NOT NULL,
    config jsonb NOT NULL,
    secret_ref uuid NOT NULL,
    connection_status character varying(32) NOT NULL,
    status_before_disable character varying(32),
    sync_status character varying(32) DEFAULT 'NO_TASKS'::character varying NOT NULL,
    asset_count integer DEFAULT 0 NOT NULL,
    last_checked_at timestamp with time zone,
    last_error jsonb,
    version bigint DEFAULT 1 NOT NULL,
    created_by character varying(160) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    ontology_id uuid NOT NULL,
    CONSTRAINT data_sources_asset_count_check CHECK ((asset_count >= 0)),
    CONSTRAINT data_sources_connection_status_check CHECK (((connection_status)::text = ANY (ARRAY[('UNTESTED'::character varying)::text, ('TESTING'::character varying)::text, ('HEALTHY'::character varying)::text, ('HEALTHY_RESTRICTED'::character varying)::text, ('ERROR'::character varying)::text, ('DISABLED'::character varying)::text]))),
    CONSTRAINT data_sources_source_type_check CHECK (((source_type)::text = ANY (ARRAY[('S3_CSV'::character varying)::text, ('MYSQL'::character varying)::text, ('POSTGRESQL'::character varying)::text, ('KAFKA'::character varying)::text, ('EXTERNAL_PULSAR'::character varying)::text]))),
    CONSTRAINT data_sources_sync_status_check CHECK (((sync_status)::text = ANY (ARRAY[('NO_TASKS'::character varying)::text, ('IDLE'::character varying)::text, ('RUNNING'::character varying)::text, ('STREAMING'::character varying)::text, ('PARTIAL_FAILURE'::character varying)::text, ('ALL_FAILURE'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.dataset_materialization_rows (
    correlation_id character varying(240) NOT NULL,
    event_id uuid NOT NULL,
    ontology_id uuid NOT NULL,
    message_id character varying(512) NOT NULL,
    payload jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    dataset_id uuid NOT NULL
);

CREATE TABLE IF NOT EXISTS control.dataset_object_import_errors (
    job_id uuid NOT NULL,
    row_number bigint NOT NULL,
    object_id character varying(512),
    field_id character varying(160),
    error_code character varying(80) NOT NULL,
    safe_message character varying(1000) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.dataset_object_import_jobs (
    id uuid NOT NULL,
    ontology_id uuid NOT NULL,
    mapping_id uuid NOT NULL,
    dataset_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    mode character varying(16) NOT NULL,
    status character varying(24) DEFAULT 'QUEUED'::character varying NOT NULL,
    inserted_count bigint DEFAULT 0 NOT NULL,
    updated_count bigint DEFAULT 0 NOT NULL,
    deleted_count bigint DEFAULT 0 NOT NULL,
    unchanged_count bigint DEFAULT 0 NOT NULL,
    failed_count bigint DEFAULT 0 NOT NULL,
    cancel_requested boolean DEFAULT false NOT NULL,
    safe_error character varying(1000),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    started_at timestamp with time zone,
    completed_at timestamp with time zone,
    CONSTRAINT dataset_object_import_jobs_mode_check CHECK (((mode)::text = ANY ((ARRAY['UPSERT'::character varying, 'REPLACE'::character varying])::text ARRAY))),
    CONSTRAINT dataset_object_import_jobs_status_check CHECK (((status)::text = ANY ((ARRAY['QUEUED'::character varying, 'VALIDATING'::character varying, 'MERGING'::character varying, 'COMPLETED'::character varying, 'PARTIAL'::character varying, 'FAILED'::character varying, 'CANCELLED'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.dataset_object_import_staging (
    job_id uuid NOT NULL,
    row_number bigint NOT NULL,
    object_id character varying(512) NOT NULL,
    payload jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.dataset_object_mappings (
    id uuid NOT NULL,
    ontology_id uuid NOT NULL,
    dataset_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    identity_field character varying(240) NOT NULL,
    title_field character varying(240) NOT NULL,
    field_mappings jsonb NOT NULL,
    default_mode character varying(16) DEFAULT 'UPSERT'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT dataset_object_mappings_mode_check CHECK (((default_mode)::text = ANY ((ARRAY['UPSERT'::character varying, 'REPLACE'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.dataset_rows (
    dataset_id uuid NOT NULL,
    row_number bigint NOT NULL,
    body jsonb NOT NULL
);

CREATE TABLE IF NOT EXISTS control.datasets (
    id uuid NOT NULL,
    name character varying(240) NOT NULL,
    normalized_name character varying(240) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    pipeline_id uuid,
    schema jsonb DEFAULT '[]' FORMAT JSON NOT NULL,
    row_count bigint DEFAULT 0 NOT NULL,
    status character varying(24) NOT NULL,
    object_key character varying(1000),
    owner_id character varying(240) NOT NULL,
    owner_name character varying(240) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    ontology_id uuid NOT NULL,
    output_node_id character varying(120),
    api_id character varying(160) NOT NULL,
    source_kind character varying(24) DEFAULT 'PIPELINE'::character varying NOT NULL,
    CONSTRAINT datasets_source_kind_check CHECK (((source_kind)::text = ANY (ARRAY[('MANUAL'::character varying)::text, ('PIPELINE'::character varying)::text]))),
    CONSTRAINT datasets_status_check CHECK (((status)::text = ANY (ARRAY[('BUILDING'::character varying)::text, ('READY'::character varying)::text, ('FAILED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.function_parameters (
    id uuid NOT NULL,
    function_version_id uuid NOT NULL,
    api_name character varying(160) NOT NULL,
    display_name character varying(240) NOT NULL,
    value_type character varying(48) NOT NULL,
    required boolean DEFAULT false NOT NULL
);

CREATE TABLE IF NOT EXISTS control.function_type_versions (
    version_id uuid NOT NULL,
    resource_id uuid NOT NULL,
    output_type character varying(48) NOT NULL,
    query_dsl jsonb NOT NULL,
    dependency_ids uuid ARRAY DEFAULT ARRAY[] NOT NULL,
    timeout_ms integer NOT NULL,
    max_results integer NOT NULL,
    cache_seconds integer NOT NULL,
    CONSTRAINT function_type_versions_cache_seconds_check CHECK (((cache_seconds >= 0) AND (cache_seconds <= 86400))),
    CONSTRAINT function_type_versions_max_results_check CHECK (((max_results >= 1) AND (max_results <= 10000))),
    CONSTRAINT function_type_versions_timeout_ms_check CHECK (((timeout_ms >= 100) AND (timeout_ms <= 30000)))
);

CREATE TABLE IF NOT EXISTS control.function_types (
    resource_id uuid NOT NULL
);

CREATE TABLE IF NOT EXISTS control.index_rebuild_jobs (
    rebuild_id uuid NOT NULL,
    requested_by character varying(240) NOT NULL,
    correlation_id character varying(240) NOT NULL,
    target_index character varying(240),
    object_count bigint DEFAULT 0 NOT NULL,
    status character varying(24) NOT NULL,
    safe_error character varying(1000),
    requested_at timestamp with time zone NOT NULL,
    started_at timestamp with time zone,
    completed_at timestamp with time zone,
    ontology_id uuid NOT NULL,
    CONSTRAINT index_rebuild_jobs_status_check CHECK (((status)::text = ANY (ARRAY[('RECEIVED'::character varying)::text, ('RUNNING'::character varying)::text, ('SUCCEEDED'::character varying)::text, ('FAILED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.interface_implementations (
    id uuid NOT NULL,
    interface_version_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    slot_id uuid NOT NULL,
    property_id uuid NOT NULL
);

CREATE TABLE IF NOT EXISTS control.interface_slots (
    id uuid NOT NULL,
    interface_version_id uuid NOT NULL,
    api_name character varying(160) NOT NULL,
    display_name character varying(240) NOT NULL,
    value_type character varying(24) NOT NULL,
    required boolean DEFAULT false NOT NULL
);

CREATE TABLE IF NOT EXISTS control.interface_versions (
    version_id uuid NOT NULL,
    resource_id uuid NOT NULL
);

CREATE TABLE IF NOT EXISTS control.link_type_versions (
    version_id uuid NOT NULL,
    resource_id uuid NOT NULL,
    left_object_type_id uuid NOT NULL,
    right_object_type_id uuid NOT NULL,
    cardinality character varying(8) NOT NULL,
    source_mode character varying(24) NOT NULL,
    source_property_id uuid,
    pipeline_id uuid,
    left_display_name character varying(240) NOT NULL,
    right_display_name character varying(240) NOT NULL,
    CONSTRAINT link_type_versions_cardinality_check CHECK (((cardinality)::text = ANY (ARRAY[('1:1'::character varying)::text, ('1:N'::character varying)::text, ('N:1'::character varying)::text, ('N:M'::character varying)::text]))),
    CONSTRAINT link_type_versions_source_mode_check CHECK (((source_mode)::text = ANY (ARRAY[('FOREIGN_KEY'::character varying)::text, ('MANUAL'::character varying)::text, ('PIPELINE'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.object_instance_bulk_idempotency (
    ontology_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    idempotency_key character varying(240) NOT NULL,
    request_hash character varying(64) NOT NULL,
    response jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone DEFAULT (now() + INTERVAL '24' HOUR) NOT NULL
);

CREATE TABLE IF NOT EXISTS control.object_instance_idempotency (
    ontology_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    idempotency_key character varying(240) NOT NULL,
    request_hash character varying(64) NOT NULL,
    object_id character varying(512) NOT NULL,
    response_version bigint NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone DEFAULT (now() + INTERVAL '24' HOUR) NOT NULL
);

CREATE TABLE IF NOT EXISTS control.object_instance_outbox (
    id uuid NOT NULL,
    event_id uuid NOT NULL,
    ontology_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    object_id character varying(512) NOT NULL,
    version bigint NOT NULL,
    correlation_id uuid NOT NULL,
    topic character varying(512) NOT NULL,
    message_key character varying(1024) NOT NULL,
    payload jsonb NOT NULL,
    status character varying(16) DEFAULT 'PENDING'::character varying NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    next_attempt_at timestamp with time zone DEFAULT now() NOT NULL,
    last_error character varying(1000),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    published_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT object_instance_outbox_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'PUBLISHING'::character varying, 'PUBLISHED'::character varying, 'FAILED'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.object_instance_projection_state (
    target character varying(24) NOT NULL,
    ontology_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    object_id character varying(512) NOT NULL,
    projected_version bigint DEFAULT 0 NOT NULL,
    status character varying(24) DEFAULT 'PENDING'::character varying NOT NULL,
    last_event_id uuid,
    last_error character varying(1000),
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT object_instance_projection_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'PROJECTED'::character varying, 'DEGRADED'::character varying, 'DLQ'::character varying, 'STALE'::character varying])::text ARRAY))),
    CONSTRAINT object_instance_projection_target_check CHECK (((target)::text = ANY ((ARRAY['HUGEGRAPH'::character varying, 'OPENSEARCH'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.object_instance_reconciliation_differences (
    job_id uuid NOT NULL,
    target character varying(24) NOT NULL,
    object_id character varying(512) NOT NULL,
    difference_kind character varying(16) NOT NULL,
    authoritative_version bigint,
    projected_version bigint,
    repair_status character varying(16) DEFAULT 'PENDING'::character varying NOT NULL,
    safe_error character varying(1000),
    CONSTRAINT object_instance_reconciliation_difference_kind_check CHECK (((difference_kind)::text = ANY ((ARRAY['MISSING'::character varying, 'STALE'::character varying, 'EXTRA'::character varying])::text ARRAY))),
    CONSTRAINT object_instance_reconciliation_target_check CHECK (((target)::text = ANY ((ARRAY['HUGEGRAPH'::character varying, 'OPENSEARCH'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.object_instance_reconciliation_jobs (
    id uuid NOT NULL,
    ontology_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    status character varying(24) DEFAULT 'QUEUED'::character varying NOT NULL,
    repair boolean DEFAULT true NOT NULL,
    missing_count bigint DEFAULT 0 NOT NULL,
    stale_count bigint DEFAULT 0 NOT NULL,
    extra_count bigint DEFAULT 0 NOT NULL,
    repaired_count bigint DEFAULT 0 NOT NULL,
    safe_error character varying(1000),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    started_at timestamp with time zone,
    completed_at timestamp with time zone,
    CONSTRAINT object_instance_reconciliation_jobs_status_check CHECK (((status)::text = ANY ((ARRAY['QUEUED'::character varying, 'RUNNING'::character varying, 'COMPLETED'::character varying, 'PARTIAL'::character varying, 'FAILED'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.object_instance_table_registry (
    ontology_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    object_type_api_name character varying(160) NOT NULL,
    object_type_physical_key character varying(160) NOT NULL,
    schema_name character varying(63) DEFAULT 'instance'::character varying NOT NULL,
    table_name character varying(63) NOT NULL,
    schema_version integer DEFAULT 1 NOT NULL,
    status character varying(24) DEFAULT 'READY'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT object_instance_table_registry_status_check CHECK (((status)::text = ANY ((ARRAY['CREATING'::character varying, 'READY'::character varying, 'MIGRATING'::character varying, 'BLOCKED'::character varying, 'DELETING'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.object_properties (
    type_id character varying(160) NOT NULL,
    property_id character varying(160) NOT NULL,
    value_type character varying(24) NOT NULL,
    required boolean DEFAULT false NOT NULL,
    searchable boolean DEFAULT true NOT NULL,
    sensitive boolean DEFAULT false NOT NULL,
    ontology_id uuid NOT NULL,
    CONSTRAINT object_properties_value_type_check CHECK (((value_type)::text = ANY (ARRAY[('BOOLEAN'::character varying)::text, ('DATE'::character varying)::text, ('DECIMAL'::character varying)::text, ('INTEGER'::character varying)::text, ('JSON'::character varying)::text, ('TEXT'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.object_type_versions (
    version_id uuid NOT NULL,
    resource_id uuid NOT NULL,
    source_mode character varying(24) NOT NULL,
    primary_pipeline_id uuid,
    primary_property_id uuid,
    title_property_id uuid,
    object_count bigint DEFAULT 0 NOT NULL,
    projection_status character varying(24) DEFAULT 'NOT_DEPLOYED'::character varying NOT NULL,
    CONSTRAINT object_type_versions_source_mode_check CHECK (((source_mode)::text = ANY ((ARRAY['ACTION'::character varying, 'DATASET'::character varying, 'PIPELINE'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.object_types (
    type_id character varying(160) NOT NULL,
    display_name character varying(240) NOT NULL,
    active boolean DEFAULT true NOT NULL,
    ontology_id uuid NOT NULL
);

CREATE TABLE IF NOT EXISTS control.ontologies (
    id uuid NOT NULL,
    api_name character varying(160) NOT NULL,
    display_name character varying(240) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    icon character varying(32) DEFAULT 'deployment-unit'::character varying NOT NULL,
    color character varying(24) DEFAULT '#3157d5'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.ontology_health_issues (
    id uuid NOT NULL,
    issue_key character varying(320) NOT NULL,
    severity character varying(16) NOT NULL,
    category character varying(80) NOT NULL,
    resource_id uuid,
    title character varying(240) NOT NULL,
    evidence text DEFAULT ''::text NOT NULL,
    recommendation text DEFAULT ''::text NOT NULL,
    owner_name character varying(240),
    status character varying(24) DEFAULT 'OPEN'::character varying NOT NULL,
    first_seen_at timestamp with time zone DEFAULT now() NOT NULL,
    last_seen_at timestamp with time zone DEFAULT now() NOT NULL,
    accepted_until timestamp with time zone,
    ontology_id uuid NOT NULL,
    CONSTRAINT ontology_health_issues_severity_check CHECK (((severity)::text = ANY (ARRAY[('INFO'::character varying)::text, ('WARNING'::character varying)::text, ('ERROR'::character varying)::text, ('CRITICAL'::character varying)::text]))),
    CONSTRAINT ontology_health_issues_status_check CHECK (((status)::text = ANY (ARRAY[('OPEN'::character varying)::text, ('ACCEPTED'::character varying)::text, ('RESOLVED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.ontology_mappings (
    id uuid NOT NULL,
    resource_version_id uuid NOT NULL,
    pipeline_id uuid,
    pipeline_version integer,
    sink_node_id character varying(160),
    source_field character varying(240),
    property_id uuid,
    transform_path text ARRAY DEFAULT ARRAY[] NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.ontology_resource_versions (
    id uuid NOT NULL,
    resource_id uuid NOT NULL,
    version integer NOT NULL,
    lifecycle character varying(24) NOT NULL,
    display_name character varying(240) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    maturity character varying(24) NOT NULL,
    promoted boolean DEFAULT false NOT NULL,
    tags text ARRAY DEFAULT ARRAY[] NOT NULL,
    definition jsonb DEFAULT '{}' FORMAT JSON NOT NULL,
    fingerprint character varying(64) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    published_at timestamp with time zone,
    CONSTRAINT ontology_resource_versions_lifecycle_check CHECK (((lifecycle)::text = ANY (ARRAY[('DRAFT'::character varying)::text, ('IN_REVIEW'::character varying)::text, ('APPROVED'::character varying)::text, ('PUBLISHED'::character varying)::text, ('REJECTED'::character varying)::text, ('RETIRED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.ontology_resources (
    id uuid NOT NULL,
    kind character varying(24) NOT NULL,
    api_name character varying(160) NOT NULL,
    display_name character varying(240) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    physical_key character varying(160) NOT NULL,
    maturity character varying(24) NOT NULL,
    promoted boolean DEFAULT false NOT NULL,
    tags text ARRAY DEFAULT ARRAY[] NOT NULL,
    etag bigint DEFAULT 1 NOT NULL,
    latest_version integer DEFAULT 1 NOT NULL,
    active_version integer,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    ontology_id uuid NOT NULL,
    CONSTRAINT ontology_resources_kind_check CHECK (((kind)::text = ANY (ARRAY[('OBJECT_TYPE'::character varying)::text, ('LINK_TYPE'::character varying)::text, ('INTERFACE'::character varying)::text, ('ACTION'::character varying)::text, ('FUNCTION'::character varying)::text]))),
    CONSTRAINT ontology_resources_maturity_check CHECK (((maturity)::text = ANY (ARRAY[('EXPERIMENTAL'::character varying)::text, ('ACTIVE'::character varying)::text, ('DEPRECATED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.pipeline_checkpoints (
    id uuid NOT NULL,
    pipeline_run_id uuid NOT NULL,
    checkpoint_type character varying(24) NOT NULL,
    external_id character varying(240),
    location character varying(1000),
    status character varying(24) NOT NULL,
    size_bytes bigint,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_control_event_receipts (
    event_id uuid NOT NULL,
    message_id character varying(256) NOT NULL,
    received_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_dependencies (
    id uuid NOT NULL,
    pipeline_version_id uuid NOT NULL,
    dependency_type character varying(40) NOT NULL,
    resource_id character varying(240) NOT NULL,
    resource_name character varying(480),
    node_id character varying(160),
    metadata jsonb DEFAULT '{}' FORMAT JSON NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_drafts (
    pipeline_id uuid NOT NULL,
    base_version integer,
    graph jsonb NOT NULL,
    runtime jsonb NOT NULL,
    schedule jsonb NOT NULL,
    etag bigint DEFAULT 1 NOT NULL,
    updated_by character varying(160) NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_object_materialization_rows (
    event_id uuid NOT NULL,
    run_id uuid NOT NULL,
    output_node_id character varying(240) NOT NULL,
    object_id character varying(512) NOT NULL,
    payload jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_object_materializations (
    run_id uuid NOT NULL,
    output_node_id character varying(240) NOT NULL,
    correlation_id uuid NOT NULL,
    ontology_id uuid NOT NULL,
    pipeline_id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    object_type_api_name character varying(160) NOT NULL,
    pipeline_mode character varying(16) NOT NULL,
    expected_rows bigint,
    received_rows bigint DEFAULT 0 NOT NULL,
    inserted_count bigint DEFAULT 0 NOT NULL,
    updated_count bigint DEFAULT 0 NOT NULL,
    deleted_count bigint DEFAULT 0 NOT NULL,
    unchanged_count bigint DEFAULT 0 NOT NULL,
    failed_count bigint DEFAULT 0 NOT NULL,
    status character varying(24) DEFAULT 'RECEIVING'::character varying NOT NULL,
    safe_error character varying(1000),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT pipeline_object_materializations_mode_check CHECK (((pipeline_mode)::text = ANY ((ARRAY['BATCH'::character varying, 'STREAMING'::character varying])::text ARRAY))),
    CONSTRAINT pipeline_object_materializations_status_check CHECK (((status)::text = ANY ((ARRAY['RECEIVING'::character varying, 'MERGING'::character varying, 'COMPLETED'::character varying, 'FAILED'::character varying])::text ARRAY)))
);

CREATE TABLE IF NOT EXISTS control.pipeline_object_membership_stage (
    run_id uuid NOT NULL,
    ontology_id uuid NOT NULL,
    pipeline_id uuid NOT NULL,
    object_type character varying(160) NOT NULL,
    object_id character varying(320) NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_object_memberships (
    ontology_id uuid NOT NULL,
    pipeline_id uuid NOT NULL,
    object_type character varying(160) NOT NULL,
    object_id character varying(320) NOT NULL,
    last_seen_run_id uuid NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_preview_runs (
    id uuid NOT NULL,
    pipeline_id uuid NOT NULL,
    draft_etag bigint NOT NULL,
    node_id character varying(160) NOT NULL,
    status character varying(24) NOT NULL,
    flink_job_id character varying(160),
    rows jsonb DEFAULT '[]' FORMAT JSON NOT NULL,
    schema_snapshot jsonb DEFAULT '[]' FORMAT JSON NOT NULL,
    diagnostic jsonb,
    requested_by character varying(160) NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    expires_at timestamp with time zone NOT NULL,
    graph jsonb,
    runtime jsonb,
    row_count integer DEFAULT 0 NOT NULL,
    size_bytes bigint DEFAULT 0 NOT NULL,
    row_limit integer DEFAULT 100 NOT NULL,
    CONSTRAINT pipeline_preview_runs_row_limit_check CHECK (((row_limit >= 1) AND (row_limit <= 100)))
);

CREATE TABLE IF NOT EXISTS control.pipeline_run_events (
    id uuid NOT NULL,
    pipeline_run_id uuid NOT NULL,
    sequence bigint NOT NULL,
    event_type character varying(40) NOT NULL,
    status character varying(24),
    message character varying(1000) NOT NULL,
    safe_details jsonb DEFAULT '{}' FORMAT JSON NOT NULL,
    occurred_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_run_stages (
    id uuid NOT NULL,
    pipeline_run_id uuid NOT NULL,
    stage_order integer NOT NULL,
    stage_type character varying(40) NOT NULL,
    status character varying(24) NOT NULL,
    correlation_id character varying(240) NOT NULL,
    flink_job_id character varying(160),
    event_position jsonb,
    read_count bigint DEFAULT 0 NOT NULL,
    written_count bigint DEFAULT 0 NOT NULL,
    rejected_count bigint DEFAULT 0 NOT NULL,
    started_at timestamp with time zone,
    completed_at timestamp with time zone
);

CREATE TABLE IF NOT EXISTS control.pipeline_runs (
    id uuid NOT NULL,
    pipeline_id uuid NOT NULL,
    trigger_type character varying(24) NOT NULL,
    status character varying(24) NOT NULL,
    flink_job_id character varying(160),
    correlation_id character varying(240) NOT NULL,
    read_count bigint DEFAULT 0 NOT NULL,
    written_count bigint DEFAULT 0 NOT NULL,
    rejected_count bigint DEFAULT 0 NOT NULL,
    started_at timestamp with time zone NOT NULL,
    completed_at timestamp with time zone,
    pipeline_version_id uuid,
    retry_of uuid,
    requested_by character varying(160),
    requested_by_name character varying(240),
    diagnostic jsonb,
    projection_status character varying(24),
    savepoint_path character varying(1000),
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_schedules (
    pipeline_id uuid NOT NULL,
    enabled boolean DEFAULT false NOT NULL,
    schedule_type character varying(24) DEFAULT 'MANUAL'::character varying NOT NULL,
    cron_expression character varying(160),
    run_at timestamp with time zone,
    concurrency_policy character varying(24) DEFAULT 'SKIP'::character varying NOT NULL,
    next_run_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_versions (
    id uuid NOT NULL,
    pipeline_id uuid NOT NULL,
    version integer NOT NULL,
    graph jsonb NOT NULL,
    pipeline_ir jsonb NOT NULL,
    job_spec jsonb NOT NULL,
    content_hash character varying(64) NOT NULL,
    validation jsonb NOT NULL,
    published_by character varying(160) NOT NULL,
    published_by_name character varying(240) NOT NULL,
    published_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipeline_workloads (
    id uuid NOT NULL,
    workspace_id uuid NOT NULL,
    workload_kind character varying(16) NOT NULL,
    object_key character varying(512) NOT NULL,
    payload_hash character varying(64) NOT NULL,
    status character varying(24) DEFAULT 'ACTIVE'::character varying NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    consumed_at timestamp with time zone,
    deleted_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.pipelines (
    id uuid NOT NULL,
    name character varying(240) NOT NULL,
    data_source_id uuid NOT NULL,
    source_asset_id uuid,
    mode character varying(16) NOT NULL,
    status character varying(24) NOT NULL,
    owner_id character varying(160) NOT NULL,
    owner_name character varying(240) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    description character varying(1000),
    normalized_name character varying(240) NOT NULL,
    template character varying(40) DEFAULT 'BLANK'::character varying NOT NULL,
    lifecycle character varying(24) DEFAULT 'DRAFT'::character varying NOT NULL,
    run_status character varying(24) DEFAULT 'NEVER_RUN'::character varying NOT NULL,
    target_summary character varying(480),
    schedule_summary character varying(240) DEFAULT 'MANUAL'::character varying NOT NULL,
    published_version integer,
    row_version bigint DEFAULT 1 NOT NULL,
    last_run_at timestamp with time zone,
    archived_at timestamp with time zone,
    ontology_id uuid NOT NULL,
    CONSTRAINT pipelines_lifecycle_check CHECK (((lifecycle)::text = ANY (ARRAY[('DRAFT'::character varying)::text, ('IN_REVIEW'::character varying)::text, ('PUBLISHED'::character varying)::text, ('PAUSED'::character varying)::text, ('ARCHIVED'::character varying)::text]))),
    CONSTRAINT pipelines_mode_check CHECK (((mode)::text = ANY (ARRAY[('BATCH'::character varying)::text, ('STREAMING'::character varying)::text]))),
    CONSTRAINT pipelines_run_status_check CHECK (((run_status)::text = ANY (ARRAY[('NEVER_RUN'::character varying)::text, ('HEALTHY'::character varying)::text, ('RUNNING'::character varying)::text, ('LIVE'::character varying)::text, ('DEGRADED'::character varying)::text, ('FAILED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.projection_batches (
    id uuid NOT NULL,
    pipeline_run_id uuid NOT NULL,
    correlation_id character varying(240) NOT NULL,
    expected_events bigint DEFAULT 0 NOT NULL,
    acknowledged_events bigint DEFAULT 0 NOT NULL,
    failed_events bigint DEFAULT 0 NOT NULL,
    status character varying(24) DEFAULT 'PENDING'::character varying NOT NULL,
    completed_at timestamp with time zone
);

CREATE TABLE IF NOT EXISTS control.projection_failures (
    failure_id uuid NOT NULL,
    event_id uuid,
    error_code character varying(80) NOT NULL,
    retryable boolean NOT NULL,
    attempt integer NOT NULL,
    safe_message character varying(1000) NOT NULL,
    failed_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.projection_fk_relations (
    ontology_id uuid NOT NULL,
    relation_type character varying(160) NOT NULL,
    source_object_type character varying(160) NOT NULL,
    source_object_id character varying(320) NOT NULL,
    target_object_type character varying(160) NOT NULL,
    target_object_id character varying(320) NOT NULL,
    relation_id character varying(512) NOT NULL,
    status character varying(24) NOT NULL,
    last_error character varying(1000),
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT projection_fk_relations_status_check CHECK (((status)::text = ANY (ARRAY[('PENDING'::character varying)::text, ('PROJECTED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.projection_ledger (
    event_id uuid NOT NULL,
    event_type character varying(48) NOT NULL,
    topic character varying(320) NOT NULL,
    message_id character varying(320) NOT NULL,
    entity_key character varying(512) NOT NULL,
    projection_sequence bigint NOT NULL,
    correlation_id character varying(240) NOT NULL,
    graph_element_id text,
    status character varying(24) NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    last_error_code character varying(80),
    last_error_message character varying(1000),
    received_at timestamp with time zone DEFAULT now() NOT NULL,
    graph_applied_at timestamp with time zone,
    projected_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    ontology_id uuid NOT NULL,
    CONSTRAINT projection_ledger_status_check CHECK (((status)::text = ANY (ARRAY[('RECEIVED'::character varying)::text, ('GRAPH_APPLIED'::character varying)::text, ('PROJECTED'::character varying)::text, ('DEGRADED'::character varying)::text, ('STALE'::character varying)::text, ('DLQ'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.projection_operations (
    operation_id uuid NOT NULL,
    idempotency_key character varying(240) NOT NULL,
    correlation_id character varying(240) NOT NULL,
    edit_count integer NOT NULL,
    status character varying(24) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    ontology_id uuid NOT NULL,
    CONSTRAINT projection_operations_edit_count_check CHECK (((edit_count >= 1) AND (edit_count <= 100))),
    CONSTRAINT projection_operations_status_check CHECK (((status)::text = ANY (ARRAY[('RECEIVED'::character varying)::text, ('PROJECTING'::character varying)::text, ('PROJECTED'::character varying)::text, ('DEGRADED'::character varying)::text, ('FAILED'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.properties (
    id uuid NOT NULL,
    object_type_id uuid NOT NULL,
    api_name character varying(160) NOT NULL,
    physical_key character varying(160) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.property_versions (
    id uuid NOT NULL,
    property_id uuid NOT NULL,
    object_type_version_id uuid NOT NULL,
    display_name character varying(240) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    value_type character varying(24) NOT NULL,
    required boolean DEFAULT false NOT NULL,
    primary_key boolean DEFAULT false NOT NULL,
    title_property boolean DEFAULT false NOT NULL,
    searchable boolean DEFAULT true NOT NULL,
    filterable boolean DEFAULT true NOT NULL,
    sortable boolean DEFAULT false NOT NULL,
    sensitive boolean DEFAULT false NOT NULL,
    masking_policy character varying(80),
    analyzer character varying(80),
    source_field character varying(240),
    enum_values text ARRAY DEFAULT ARRAY[] NOT NULL,
    action_writable boolean DEFAULT true NOT NULL,
    CONSTRAINT property_versions_value_type_check CHECK (((value_type)::text = ANY (ARRAY[('STRING'::character varying)::text, ('INTEGER'::character varying)::text, ('LONG'::character varying)::text, ('DECIMAL'::character varying)::text, ('BOOLEAN'::character varying)::text, ('DATE'::character varying)::text, ('DATETIME'::character varying)::text, ('ENUM'::character varying)::text, ('STRING_ARRAY'::character varying)::text, ('INTEGER_ARRAY'::character varying)::text, ('JSON'::character varying)::text])))
);

CREATE TABLE IF NOT EXISTS control.relation_projection_state (
    ontology_id uuid NOT NULL,
    entity_key character varying(1200) NOT NULL,
    projection_sequence bigint DEFAULT 1 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE IF NOT EXISTS control.relation_types (
    type_id character varying(160) NOT NULL,
    source_type_id character varying(160) NOT NULL,
    target_type_id character varying(160) NOT NULL,
    active boolean DEFAULT true NOT NULL,
    source_mode character varying(24) DEFAULT 'FOREIGN_KEY'::character varying NOT NULL,
    source_property_id character varying(160),
    ontology_id uuid NOT NULL,
    CONSTRAINT relation_types_source_mode_check CHECK (((source_mode)::text = ANY (ARRAY[('FOREIGN_KEY'::character varying)::text, ('MANUAL'::character varying)::text, ('PIPELINE'::character varying)::text])))
);

ALTER TABLE control.action_executions
    ADD CONSTRAINT IF NOT EXISTS action_executions_correlation_id_key UNIQUE (correlation_id);

ALTER TABLE control.action_executions
    ADD CONSTRAINT IF NOT EXISTS action_executions_idempotency_key_key UNIQUE (idempotency_key);

ALTER TABLE control.action_executions
    ADD CONSTRAINT IF NOT EXISTS action_executions_pkey PRIMARY KEY (id);

ALTER TABLE control.action_executions
    ADD CONSTRAINT IF NOT EXISTS action_executions_preview_id_key UNIQUE (preview_id);

ALTER TABLE control.action_mutation_outbox
    ADD CONSTRAINT IF NOT EXISTS action_mutation_outbox_execution_id_key UNIQUE (execution_id);

ALTER TABLE control.action_mutation_outbox
    ADD CONSTRAINT IF NOT EXISTS action_mutation_outbox_pkey PRIMARY KEY (id);

ALTER TABLE control.action_parameters
    ADD CONSTRAINT IF NOT EXISTS action_parameters_action_version_id_api_name_key UNIQUE (action_version_id, api_name);

ALTER TABLE control.action_parameters
    ADD CONSTRAINT IF NOT EXISTS action_parameters_pkey PRIMARY KEY (id);

ALTER TABLE control.action_previews
    ADD CONSTRAINT IF NOT EXISTS action_previews_pkey PRIMARY KEY (id);

ALTER TABLE control.action_previews
    ADD CONSTRAINT IF NOT EXISTS action_previews_token_hash_key UNIQUE (token_hash);

ALTER TABLE control.action_type_versions
    ADD CONSTRAINT IF NOT EXISTS action_type_versions_pkey PRIMARY KEY (version_id);

ALTER TABLE control.action_types
    ADD CONSTRAINT IF NOT EXISTS action_types_pkey PRIMARY KEY (resource_id);

ALTER TABLE control.agent_conversations
    ADD CONSTRAINT IF NOT EXISTS agent_conversations_pkey PRIMARY KEY (id);

ALTER TABLE control.agent_messages
    ADD CONSTRAINT IF NOT EXISTS agent_messages_pkey PRIMARY KEY (id);

ALTER TABLE control.connection_secrets
    ADD CONSTRAINT IF NOT EXISTS connection_secrets_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_data_sources
    ADD CONSTRAINT IF NOT EXISTS dashboard_data_sources_draft_id_stable_id_key UNIQUE (draft_id, stable_id);

ALTER TABLE control.dashboard_data_sources
    ADD CONSTRAINT IF NOT EXISTS dashboard_data_sources_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_data_sources
    ADD CONSTRAINT IF NOT EXISTS dashboard_data_sources_version_id_stable_id_key UNIQUE (version_id, stable_id);

ALTER TABLE control.dashboard_dependencies
    ADD CONSTRAINT IF NOT EXISTS dashboard_dependencies_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_dependencies
    ADD CONSTRAINT IF NOT EXISTS dashboard_dependencies_version_id_dependency_kind_resource__key UNIQUE (version_id, dependency_kind, resource_id);

ALTER TABLE control.dashboard_drafts
    ADD CONSTRAINT IF NOT EXISTS dashboard_drafts_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_edit_locks
    ADD CONSTRAINT IF NOT EXISTS dashboard_edit_locks_lease_token_key UNIQUE (lease_token);

ALTER TABLE control.dashboard_edit_locks
    ADD CONSTRAINT IF NOT EXISTS dashboard_edit_locks_pkey PRIMARY KEY (dashboard_id);

ALTER TABLE control.dashboard_favorites
    ADD CONSTRAINT IF NOT EXISTS dashboard_favorites_pkey PRIMARY KEY (dashboard_id, user_id);

ALTER TABLE control.dashboard_filter_bindings
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_bindings_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_filter_variables
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_variables_draft_id_stable_id_key UNIQUE (draft_id, stable_id);

ALTER TABLE control.dashboard_filter_variables
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_variables_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_filter_variables
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_variables_version_id_stable_id_key UNIQUE (version_id, stable_id);

ALTER TABLE control.dashboard_health_issues
    ADD CONSTRAINT IF NOT EXISTS dashboard_health_issues_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_pages
    ADD CONSTRAINT IF NOT EXISTS dashboard_pages_draft_id_stable_id_key UNIQUE (draft_id, stable_id);

ALTER TABLE control.dashboard_pages
    ADD CONSTRAINT IF NOT EXISTS dashboard_pages_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_pages
    ADD CONSTRAINT IF NOT EXISTS dashboard_pages_version_id_stable_id_key UNIQUE (version_id, stable_id);

ALTER TABLE control.dashboard_permissions
    ADD CONSTRAINT IF NOT EXISTS dashboard_permissions_pkey PRIMARY KEY (dashboard_id, subject_type, subject_id);

ALTER TABLE control.dashboard_query_plans
    ADD CONSTRAINT IF NOT EXISTS dashboard_query_plans_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_query_plans
    ADD CONSTRAINT IF NOT EXISTS dashboard_query_plans_version_id_key UNIQUE (version_id);

ALTER TABLE control.dashboard_query_runs
    ADD CONSTRAINT IF NOT EXISTS dashboard_query_runs_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_versions
    ADD CONSTRAINT IF NOT EXISTS dashboard_versions_dashboard_id_version_key UNIQUE (dashboard_id, version);

ALTER TABLE control.dashboard_versions
    ADD CONSTRAINT IF NOT EXISTS dashboard_versions_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_widgets
    ADD CONSTRAINT IF NOT EXISTS dashboard_widgets_draft_id_stable_id_key UNIQUE (draft_id, stable_id);

ALTER TABLE control.dashboard_widgets
    ADD CONSTRAINT IF NOT EXISTS dashboard_widgets_pkey PRIMARY KEY (id);

ALTER TABLE control.dashboard_widgets
    ADD CONSTRAINT IF NOT EXISTS dashboard_widgets_version_id_stable_id_key UNIQUE (version_id, stable_id);

ALTER TABLE control.dashboards
    ADD CONSTRAINT IF NOT EXISTS dashboards_pkey PRIMARY KEY (id);

ALTER TABLE control.data_source_asset_fields
    ADD CONSTRAINT IF NOT EXISTS data_source_asset_fields_asset_id_name_key UNIQUE (asset_id, name);

ALTER TABLE control.data_source_asset_fields
    ADD CONSTRAINT IF NOT EXISTS data_source_asset_fields_asset_id_ordinal_key UNIQUE (asset_id, ordinal);

ALTER TABLE control.data_source_asset_fields
    ADD CONSTRAINT IF NOT EXISTS data_source_asset_fields_pkey PRIMARY KEY (id);

ALTER TABLE control.data_source_assets
    ADD CONSTRAINT IF NOT EXISTS data_source_assets_data_source_id_stable_key_key UNIQUE (data_source_id, stable_key);

ALTER TABLE control.data_source_assets
    ADD CONSTRAINT IF NOT EXISTS data_source_assets_pkey PRIMARY KEY (id);

ALTER TABLE control.data_source_discovery_runs
    ADD CONSTRAINT IF NOT EXISTS data_source_discovery_runs_pkey PRIMARY KEY (id);

ALTER TABLE control.data_source_test_results
    ADD CONSTRAINT IF NOT EXISTS data_source_test_results_pkey PRIMARY KEY (id);

ALTER TABLE control.data_sources
    ADD CONSTRAINT IF NOT EXISTS data_sources_pkey PRIMARY KEY (id);

ALTER TABLE control.data_sources
    ADD CONSTRAINT IF NOT EXISTS data_sources_workspace_name_key UNIQUE (ontology_id, normalized_name);

ALTER TABLE control.dataset_materialization_rows
    ADD CONSTRAINT IF NOT EXISTS dataset_materialization_rows_pkey PRIMARY KEY (event_id);

ALTER TABLE control.dataset_object_import_errors
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_errors_pkey PRIMARY KEY (job_id, row_number, error_code);

ALTER TABLE control.dataset_object_import_jobs
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_jobs_pkey PRIMARY KEY (id);

ALTER TABLE control.dataset_object_import_staging
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_staging_job_id_object_id_key UNIQUE (job_id, object_id);

ALTER TABLE control.dataset_object_import_staging
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_staging_pkey PRIMARY KEY (job_id, row_number);

ALTER TABLE control.dataset_object_mappings
    ADD CONSTRAINT IF NOT EXISTS dataset_object_mappings_dataset_id_object_type_id_key UNIQUE (dataset_id, object_type_id);

ALTER TABLE control.dataset_object_mappings
    ADD CONSTRAINT IF NOT EXISTS dataset_object_mappings_pkey PRIMARY KEY (id);

ALTER TABLE control.dataset_rows
    ADD CONSTRAINT IF NOT EXISTS dataset_rows_pkey PRIMARY KEY (dataset_id, row_number);

ALTER TABLE control.datasets
    ADD CONSTRAINT IF NOT EXISTS datasets_ontology_name_key UNIQUE (ontology_id, normalized_name);

ALTER TABLE control.datasets
    ADD CONSTRAINT IF NOT EXISTS datasets_pipeline_output_key UNIQUE (pipeline_id, output_node_id);

ALTER TABLE control.datasets
    ADD CONSTRAINT IF NOT EXISTS datasets_pkey PRIMARY KEY (id);

ALTER TABLE control.function_parameters
    ADD CONSTRAINT IF NOT EXISTS function_parameters_function_version_id_api_name_key UNIQUE (function_version_id, api_name);

ALTER TABLE control.function_parameters
    ADD CONSTRAINT IF NOT EXISTS function_parameters_pkey PRIMARY KEY (id);

ALTER TABLE control.function_type_versions
    ADD CONSTRAINT IF NOT EXISTS function_type_versions_pkey PRIMARY KEY (version_id);

ALTER TABLE control.function_types
    ADD CONSTRAINT IF NOT EXISTS function_types_pkey PRIMARY KEY (resource_id);

ALTER TABLE control.index_rebuild_jobs
    ADD CONSTRAINT IF NOT EXISTS index_rebuild_jobs_pkey PRIMARY KEY (rebuild_id);

ALTER TABLE control.interface_implementations
    ADD CONSTRAINT IF NOT EXISTS interface_implementations_interface_version_id_object_type__key UNIQUE (interface_version_id, object_type_id, slot_id);

ALTER TABLE control.interface_implementations
    ADD CONSTRAINT IF NOT EXISTS interface_implementations_pkey PRIMARY KEY (id);

ALTER TABLE control.interface_slots
    ADD CONSTRAINT IF NOT EXISTS interface_slots_interface_version_id_api_name_key UNIQUE (interface_version_id, api_name);

ALTER TABLE control.interface_slots
    ADD CONSTRAINT IF NOT EXISTS interface_slots_pkey PRIMARY KEY (id);

ALTER TABLE control.interface_versions
    ADD CONSTRAINT IF NOT EXISTS interface_versions_pkey PRIMARY KEY (version_id);

ALTER TABLE control.link_type_versions
    ADD CONSTRAINT IF NOT EXISTS link_type_versions_pkey PRIMARY KEY (version_id);

ALTER TABLE control.object_instance_bulk_idempotency
    ADD CONSTRAINT IF NOT EXISTS object_instance_bulk_idempotency_pkey PRIMARY KEY (ontology_id, object_type_id, idempotency_key);

ALTER TABLE control.object_instance_idempotency
    ADD CONSTRAINT IF NOT EXISTS object_instance_idempotency_pkey PRIMARY KEY (ontology_id, object_type_id, idempotency_key);

ALTER TABLE control.object_instance_outbox
    ADD CONSTRAINT IF NOT EXISTS object_instance_outbox_event_id_key UNIQUE (event_id);

ALTER TABLE control.object_instance_outbox
    ADD CONSTRAINT IF NOT EXISTS object_instance_outbox_ontology_id_object_type_id_object_id_key UNIQUE (ontology_id, object_type_id, object_id, version);

ALTER TABLE control.object_instance_outbox
    ADD CONSTRAINT IF NOT EXISTS object_instance_outbox_pkey PRIMARY KEY (id);

ALTER TABLE control.object_instance_projection_state
    ADD CONSTRAINT IF NOT EXISTS object_instance_projection_state_pkey PRIMARY KEY (target, ontology_id, object_type_id, object_id);

ALTER TABLE control.object_instance_reconciliation_differences
    ADD CONSTRAINT IF NOT EXISTS object_instance_reconciliation_differences_pkey PRIMARY KEY (job_id, target, object_id, difference_kind);

ALTER TABLE control.object_instance_reconciliation_jobs
    ADD CONSTRAINT IF NOT EXISTS object_instance_reconciliation_jobs_pkey PRIMARY KEY (id);

ALTER TABLE control.object_instance_table_registry
    ADD CONSTRAINT IF NOT EXISTS object_instance_table_registry_pkey PRIMARY KEY (ontology_id, object_type_id);

ALTER TABLE control.object_instance_table_registry
    ADD CONSTRAINT IF NOT EXISTS object_instance_table_registry_schema_name_table_name_key UNIQUE (schema_name, table_name);

ALTER TABLE control.object_properties
    ADD CONSTRAINT IF NOT EXISTS object_properties_pkey PRIMARY KEY (ontology_id, type_id, property_id);

ALTER TABLE control.object_type_versions
    ADD CONSTRAINT IF NOT EXISTS object_type_versions_pkey PRIMARY KEY (version_id);

ALTER TABLE control.object_types
    ADD CONSTRAINT IF NOT EXISTS object_types_pkey PRIMARY KEY (ontology_id, type_id);

ALTER TABLE control.ontologies
    ADD CONSTRAINT IF NOT EXISTS ontologies_api_name_key UNIQUE (api_name);

ALTER TABLE control.ontologies
    ADD CONSTRAINT IF NOT EXISTS ontologies_pkey PRIMARY KEY (id);

ALTER TABLE control.ontology_health_issues
    ADD CONSTRAINT IF NOT EXISTS ontology_health_issues_ontology_issue_key_key UNIQUE (ontology_id, issue_key);

ALTER TABLE control.ontology_health_issues
    ADD CONSTRAINT IF NOT EXISTS ontology_health_issues_pkey PRIMARY KEY (id);

ALTER TABLE control.ontology_mappings
    ADD CONSTRAINT IF NOT EXISTS ontology_mappings_pkey PRIMARY KEY (id);

ALTER TABLE control.ontology_resource_versions
    ADD CONSTRAINT IF NOT EXISTS ontology_resource_versions_pkey PRIMARY KEY (id);

ALTER TABLE control.ontology_resource_versions
    ADD CONSTRAINT IF NOT EXISTS ontology_resource_versions_resource_id_version_key UNIQUE (resource_id, version);

ALTER TABLE control.ontology_resources
    ADD CONSTRAINT IF NOT EXISTS ontology_resources_physical_key_key UNIQUE (physical_key);

ALTER TABLE control.ontology_resources
    ADD CONSTRAINT IF NOT EXISTS ontology_resources_pkey PRIMARY KEY (id);

ALTER TABLE control.pipeline_checkpoints
    ADD CONSTRAINT IF NOT EXISTS pipeline_checkpoints_pkey PRIMARY KEY (id);

ALTER TABLE control.pipeline_control_event_receipts
    ADD CONSTRAINT IF NOT EXISTS pipeline_control_event_receipts_pkey PRIMARY KEY (event_id);

ALTER TABLE control.pipeline_dependencies
    ADD CONSTRAINT IF NOT EXISTS pipeline_dependencies_pipeline_version_id_dependency_type_r_key UNIQUE (pipeline_version_id, dependency_type, resource_id, node_id);

ALTER TABLE control.pipeline_dependencies
    ADD CONSTRAINT IF NOT EXISTS pipeline_dependencies_pkey PRIMARY KEY (id);

ALTER TABLE control.pipeline_drafts
    ADD CONSTRAINT IF NOT EXISTS pipeline_drafts_pkey PRIMARY KEY (pipeline_id);

ALTER TABLE control.pipeline_object_materialization_rows
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_materialization_rows_pkey PRIMARY KEY (event_id);

ALTER TABLE control.pipeline_object_materializations
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_materializations_pkey PRIMARY KEY (run_id, output_node_id);

ALTER TABLE control.pipeline_object_membership_stage
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_membership_stage_pkey PRIMARY KEY (run_id, object_type, object_id);

ALTER TABLE control.pipeline_object_memberships
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_memberships_pkey PRIMARY KEY (ontology_id, pipeline_id, object_type, object_id);

ALTER TABLE control.pipeline_preview_runs
    ADD CONSTRAINT IF NOT EXISTS pipeline_preview_runs_pkey PRIMARY KEY (id);

ALTER TABLE control.pipeline_run_events
    ADD CONSTRAINT IF NOT EXISTS pipeline_run_events_pipeline_run_id_sequence_key UNIQUE (pipeline_run_id, sequence);

ALTER TABLE control.pipeline_run_events
    ADD CONSTRAINT IF NOT EXISTS pipeline_run_events_pkey PRIMARY KEY (id);

ALTER TABLE control.pipeline_run_stages
    ADD CONSTRAINT IF NOT EXISTS pipeline_run_stages_pipeline_run_id_stage_order_key UNIQUE (pipeline_run_id, stage_order);

ALTER TABLE control.pipeline_run_stages
    ADD CONSTRAINT IF NOT EXISTS pipeline_run_stages_pkey PRIMARY KEY (id);

ALTER TABLE control.pipeline_runs
    ADD CONSTRAINT IF NOT EXISTS pipeline_runs_pkey PRIMARY KEY (id);

ALTER TABLE control.pipeline_schedules
    ADD CONSTRAINT IF NOT EXISTS pipeline_schedules_pkey PRIMARY KEY (pipeline_id);

ALTER TABLE control.pipeline_versions
    ADD CONSTRAINT IF NOT EXISTS pipeline_versions_pipeline_id_version_key UNIQUE (pipeline_id, version);

ALTER TABLE control.pipeline_versions
    ADD CONSTRAINT IF NOT EXISTS pipeline_versions_pkey PRIMARY KEY (id);

ALTER TABLE control.pipeline_workloads
    ADD CONSTRAINT IF NOT EXISTS pipeline_workloads_object_key_key UNIQUE (object_key);

ALTER TABLE control.pipeline_workloads
    ADD CONSTRAINT IF NOT EXISTS pipeline_workloads_pkey PRIMARY KEY (id);

ALTER TABLE control.pipelines
    ADD CONSTRAINT IF NOT EXISTS pipelines_pkey PRIMARY KEY (id);

ALTER TABLE control.projection_batches
    ADD CONSTRAINT IF NOT EXISTS projection_batches_pipeline_run_id_correlation_id_key UNIQUE (pipeline_run_id, correlation_id);

ALTER TABLE control.projection_batches
    ADD CONSTRAINT IF NOT EXISTS projection_batches_pkey PRIMARY KEY (id);

ALTER TABLE control.projection_failures
    ADD CONSTRAINT IF NOT EXISTS projection_failures_pkey PRIMARY KEY (failure_id);

ALTER TABLE control.projection_fk_relations
    ADD CONSTRAINT IF NOT EXISTS projection_fk_relations_pkey PRIMARY KEY (ontology_id, relation_type, source_object_type, source_object_id);

ALTER TABLE control.projection_ledger
    ADD CONSTRAINT IF NOT EXISTS projection_ledger_pkey PRIMARY KEY (event_id);

ALTER TABLE control.projection_operations
    ADD CONSTRAINT IF NOT EXISTS projection_operations_idempotency_key_key UNIQUE (idempotency_key);

ALTER TABLE control.projection_operations
    ADD CONSTRAINT IF NOT EXISTS projection_operations_pkey PRIMARY KEY (operation_id);

ALTER TABLE control.properties
    ADD CONSTRAINT IF NOT EXISTS properties_physical_key_key UNIQUE (physical_key);

ALTER TABLE control.properties
    ADD CONSTRAINT IF NOT EXISTS properties_pkey PRIMARY KEY (id);

ALTER TABLE control.property_versions
    ADD CONSTRAINT IF NOT EXISTS property_versions_pkey PRIMARY KEY (id);

ALTER TABLE control.property_versions
    ADD CONSTRAINT IF NOT EXISTS property_versions_property_id_object_type_version_id_key UNIQUE (property_id, object_type_version_id);

ALTER TABLE control.relation_projection_state
    ADD CONSTRAINT IF NOT EXISTS relation_projection_state_pkey PRIMARY KEY (ontology_id, entity_key);

ALTER TABLE control.relation_types
    ADD CONSTRAINT IF NOT EXISTS relation_types_pkey PRIMARY KEY (ontology_id, type_id);

ALTER TABLE control.action_executions
    ADD CONSTRAINT IF NOT EXISTS action_executions_action_id_fkey FOREIGN KEY (action_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.action_executions
    ADD CONSTRAINT IF NOT EXISTS action_executions_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.action_executions
    ADD CONSTRAINT IF NOT EXISTS action_executions_preview_id_fkey FOREIGN KEY (preview_id) REFERENCES control.action_previews(id);

ALTER TABLE control.action_mutation_outbox
    ADD CONSTRAINT IF NOT EXISTS action_mutation_outbox_execution_id_fkey FOREIGN KEY (execution_id) REFERENCES control.action_executions(id) ON DELETE CASCADE;

ALTER TABLE control.action_parameters
    ADD CONSTRAINT IF NOT EXISTS action_parameters_action_version_id_fkey FOREIGN KEY (action_version_id) REFERENCES control.action_type_versions(version_id);

ALTER TABLE control.action_previews
    ADD CONSTRAINT IF NOT EXISTS action_previews_action_id_fkey FOREIGN KEY (action_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.action_previews
    ADD CONSTRAINT IF NOT EXISTS action_previews_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.action_type_versions
    ADD CONSTRAINT IF NOT EXISTS action_type_versions_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.action_types(resource_id);

ALTER TABLE control.action_type_versions
    ADD CONSTRAINT IF NOT EXISTS action_type_versions_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.ontology_resource_versions(id);

ALTER TABLE control.action_types
    ADD CONSTRAINT IF NOT EXISTS action_types_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.action_types
    ADD CONSTRAINT IF NOT EXISTS action_types_target_object_type_id_fkey FOREIGN KEY (target_object_type_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.agent_conversations
    ADD CONSTRAINT IF NOT EXISTS agent_conversations_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.agent_messages
    ADD CONSTRAINT IF NOT EXISTS agent_messages_conversation_id_fkey FOREIGN KEY (conversation_id) REFERENCES control.agent_conversations(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_data_sources
    ADD CONSTRAINT IF NOT EXISTS dashboard_data_sources_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_data_sources
    ADD CONSTRAINT IF NOT EXISTS dashboard_data_sources_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES control.datasets(id);

ALTER TABLE control.dashboard_data_sources
    ADD CONSTRAINT IF NOT EXISTS dashboard_data_sources_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES control.dashboard_drafts(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_data_sources
    ADD CONSTRAINT IF NOT EXISTS dashboard_data_sources_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.dashboard_data_sources
    ADD CONSTRAINT IF NOT EXISTS dashboard_data_sources_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_dependencies
    ADD CONSTRAINT IF NOT EXISTS dashboard_dependencies_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_dependencies
    ADD CONSTRAINT IF NOT EXISTS dashboard_dependencies_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_drafts
    ADD CONSTRAINT IF NOT EXISTS dashboard_drafts_base_version_id_fkey FOREIGN KEY (base_version_id) REFERENCES control.dashboard_versions(id);

ALTER TABLE control.dashboard_drafts
    ADD CONSTRAINT IF NOT EXISTS dashboard_drafts_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_edit_locks
    ADD CONSTRAINT IF NOT EXISTS dashboard_edit_locks_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_favorites
    ADD CONSTRAINT IF NOT EXISTS dashboard_favorites_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_filter_bindings
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_bindings_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_filter_bindings
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_bindings_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES control.dashboard_drafts(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_filter_bindings
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_bindings_property_id_fkey FOREIGN KEY (property_id) REFERENCES control.properties(id);

ALTER TABLE control.dashboard_filter_bindings
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_bindings_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_filter_variables
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_variables_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_filter_variables
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_variables_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES control.dashboard_drafts(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_filter_variables
    ADD CONSTRAINT IF NOT EXISTS dashboard_filter_variables_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_health_issues
    ADD CONSTRAINT IF NOT EXISTS dashboard_health_issues_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_health_issues
    ADD CONSTRAINT IF NOT EXISTS dashboard_health_issues_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_pages
    ADD CONSTRAINT IF NOT EXISTS dashboard_pages_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_pages
    ADD CONSTRAINT IF NOT EXISTS dashboard_pages_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES control.dashboard_drafts(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_pages
    ADD CONSTRAINT IF NOT EXISTS dashboard_pages_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_permissions
    ADD CONSTRAINT IF NOT EXISTS dashboard_permissions_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_query_plans
    ADD CONSTRAINT IF NOT EXISTS dashboard_query_plans_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_query_plans
    ADD CONSTRAINT IF NOT EXISTS dashboard_query_plans_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id);

ALTER TABLE control.dashboard_query_runs
    ADD CONSTRAINT IF NOT EXISTS dashboard_query_runs_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_query_runs
    ADD CONSTRAINT IF NOT EXISTS dashboard_query_runs_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES control.dashboard_query_plans(id);

ALTER TABLE control.dashboard_query_runs
    ADD CONSTRAINT IF NOT EXISTS dashboard_query_runs_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id);

ALTER TABLE control.dashboard_versions
    ADD CONSTRAINT IF NOT EXISTS dashboard_versions_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_widgets
    ADD CONSTRAINT IF NOT EXISTS dashboard_widgets_dashboard_id_fkey FOREIGN KEY (dashboard_id) REFERENCES control.dashboards(id);

ALTER TABLE control.dashboard_widgets
    ADD CONSTRAINT IF NOT EXISTS dashboard_widgets_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES control.dashboard_drafts(id) ON DELETE CASCADE;

ALTER TABLE control.dashboard_widgets
    ADD CONSTRAINT IF NOT EXISTS dashboard_widgets_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.dashboard_versions(id) ON DELETE CASCADE;

ALTER TABLE control.dashboards
    ADD CONSTRAINT IF NOT EXISTS dashboards_active_draft_fk FOREIGN KEY (active_draft_id) REFERENCES control.dashboard_drafts(id);

ALTER TABLE control.dashboards
    ADD CONSTRAINT IF NOT EXISTS dashboards_current_version_fk FOREIGN KEY (current_version_id) REFERENCES control.dashboard_versions(id);

ALTER TABLE control.dashboards
    ADD CONSTRAINT IF NOT EXISTS dashboards_workspace_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.data_source_asset_fields
    ADD CONSTRAINT IF NOT EXISTS data_source_asset_fields_asset_id_fkey FOREIGN KEY (asset_id) REFERENCES control.data_source_assets(id) ON DELETE CASCADE;

ALTER TABLE control.data_source_assets
    ADD CONSTRAINT IF NOT EXISTS data_source_assets_data_source_id_fkey FOREIGN KEY (data_source_id) REFERENCES control.data_sources(id) ON DELETE CASCADE;

ALTER TABLE control.data_source_discovery_runs
    ADD CONSTRAINT IF NOT EXISTS data_source_discovery_runs_data_source_id_fkey FOREIGN KEY (data_source_id) REFERENCES control.data_sources(id) ON DELETE CASCADE;

ALTER TABLE control.data_source_test_results
    ADD CONSTRAINT IF NOT EXISTS data_source_test_results_data_source_id_fkey FOREIGN KEY (data_source_id) REFERENCES control.data_sources(id) ON DELETE CASCADE;

ALTER TABLE control.data_sources
    ADD CONSTRAINT IF NOT EXISTS data_sources_secret_ref_fkey FOREIGN KEY (secret_ref) REFERENCES control.connection_secrets(id);

ALTER TABLE control.data_sources
    ADD CONSTRAINT IF NOT EXISTS data_sources_workspace_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.dataset_materialization_rows
    ADD CONSTRAINT IF NOT EXISTS dataset_materialization_rows_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES control.datasets(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_materialization_rows
    ADD CONSTRAINT IF NOT EXISTS dataset_materialization_rows_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.dataset_object_import_errors
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_errors_job_id_fkey FOREIGN KEY (job_id) REFERENCES control.dataset_object_import_jobs(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_object_import_jobs
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_jobs_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES control.datasets(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_object_import_jobs
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_jobs_mapping_id_fkey FOREIGN KEY (mapping_id) REFERENCES control.dataset_object_mappings(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_object_import_jobs
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_jobs_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_object_import_jobs
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_jobs_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_object_import_staging
    ADD CONSTRAINT IF NOT EXISTS dataset_object_import_staging_job_id_fkey FOREIGN KEY (job_id) REFERENCES control.dataset_object_import_jobs(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_object_mappings
    ADD CONSTRAINT IF NOT EXISTS dataset_object_mappings_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES control.datasets(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_object_mappings
    ADD CONSTRAINT IF NOT EXISTS dataset_object_mappings_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_object_mappings
    ADD CONSTRAINT IF NOT EXISTS dataset_object_mappings_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.dataset_rows
    ADD CONSTRAINT IF NOT EXISTS dataset_rows_dataset_id_fkey FOREIGN KEY (dataset_id) REFERENCES control.datasets(id) ON DELETE CASCADE;

ALTER TABLE control.datasets
    ADD CONSTRAINT IF NOT EXISTS datasets_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id);

ALTER TABLE control.datasets
    ADD CONSTRAINT IF NOT EXISTS datasets_workspace_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.function_parameters
    ADD CONSTRAINT IF NOT EXISTS function_parameters_function_version_id_fkey FOREIGN KEY (function_version_id) REFERENCES control.function_type_versions(version_id);

ALTER TABLE control.function_type_versions
    ADD CONSTRAINT IF NOT EXISTS function_type_versions_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.function_types(resource_id);

ALTER TABLE control.function_type_versions
    ADD CONSTRAINT IF NOT EXISTS function_type_versions_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.ontology_resource_versions(id);

ALTER TABLE control.function_types
    ADD CONSTRAINT IF NOT EXISTS function_types_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.index_rebuild_jobs
    ADD CONSTRAINT IF NOT EXISTS index_rebuild_jobs_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.interface_implementations
    ADD CONSTRAINT IF NOT EXISTS interface_implementations_interface_version_id_fkey FOREIGN KEY (interface_version_id) REFERENCES control.interface_versions(version_id);

ALTER TABLE control.interface_implementations
    ADD CONSTRAINT IF NOT EXISTS interface_implementations_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.interface_implementations
    ADD CONSTRAINT IF NOT EXISTS interface_implementations_property_id_fkey FOREIGN KEY (property_id) REFERENCES control.properties(id);

ALTER TABLE control.interface_implementations
    ADD CONSTRAINT IF NOT EXISTS interface_implementations_slot_id_fkey FOREIGN KEY (slot_id) REFERENCES control.interface_slots(id);

ALTER TABLE control.interface_slots
    ADD CONSTRAINT IF NOT EXISTS interface_slots_interface_version_id_fkey FOREIGN KEY (interface_version_id) REFERENCES control.interface_versions(version_id);

ALTER TABLE control.interface_versions
    ADD CONSTRAINT IF NOT EXISTS interface_versions_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.interface_versions
    ADD CONSTRAINT IF NOT EXISTS interface_versions_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.ontology_resource_versions(id);

ALTER TABLE control.link_type_versions
    ADD CONSTRAINT IF NOT EXISTS link_type_versions_left_object_type_id_fkey FOREIGN KEY (left_object_type_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.link_type_versions
    ADD CONSTRAINT IF NOT EXISTS link_type_versions_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.link_type_versions
    ADD CONSTRAINT IF NOT EXISTS link_type_versions_right_object_type_id_fkey FOREIGN KEY (right_object_type_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.link_type_versions
    ADD CONSTRAINT IF NOT EXISTS link_type_versions_source_property_id_fkey FOREIGN KEY (source_property_id) REFERENCES control.properties(id);

ALTER TABLE control.link_type_versions
    ADD CONSTRAINT IF NOT EXISTS link_type_versions_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.ontology_resource_versions(id);

ALTER TABLE control.object_instance_bulk_idempotency
    ADD CONSTRAINT IF NOT EXISTS object_instance_bulk_idempotency_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_bulk_idempotency
    ADD CONSTRAINT IF NOT EXISTS object_instance_bulk_idempotency_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_idempotency
    ADD CONSTRAINT IF NOT EXISTS object_instance_idempotency_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_idempotency
    ADD CONSTRAINT IF NOT EXISTS object_instance_idempotency_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_outbox
    ADD CONSTRAINT IF NOT EXISTS object_instance_outbox_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_outbox
    ADD CONSTRAINT IF NOT EXISTS object_instance_outbox_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_projection_state
    ADD CONSTRAINT IF NOT EXISTS object_instance_projection_state_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_projection_state
    ADD CONSTRAINT IF NOT EXISTS object_instance_projection_state_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_reconciliation_differences
    ADD CONSTRAINT IF NOT EXISTS object_instance_reconciliation_differences_job_id_fkey FOREIGN KEY (job_id) REFERENCES control.object_instance_reconciliation_jobs(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_reconciliation_jobs
    ADD CONSTRAINT IF NOT EXISTS object_instance_reconciliation_jobs_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_reconciliation_jobs
    ADD CONSTRAINT IF NOT EXISTS object_instance_reconciliation_jobs_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_table_registry
    ADD CONSTRAINT IF NOT EXISTS object_instance_table_registry_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.object_instance_table_registry
    ADD CONSTRAINT IF NOT EXISTS object_instance_table_registry_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.object_properties
    ADD CONSTRAINT IF NOT EXISTS object_properties_ontology_id_type_id_fkey FOREIGN KEY (ontology_id, type_id) REFERENCES control.object_types(ontology_id, type_id) ON DELETE CASCADE;

ALTER TABLE control.object_type_versions
    ADD CONSTRAINT IF NOT EXISTS object_type_versions_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.object_type_versions
    ADD CONSTRAINT IF NOT EXISTS object_type_versions_version_id_fkey FOREIGN KEY (version_id) REFERENCES control.ontology_resource_versions(id);

ALTER TABLE control.object_types
    ADD CONSTRAINT IF NOT EXISTS object_types_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.ontology_health_issues
    ADD CONSTRAINT IF NOT EXISTS ontology_health_issues_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.ontology_health_issues
    ADD CONSTRAINT IF NOT EXISTS ontology_health_issues_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.ontology_mappings
    ADD CONSTRAINT IF NOT EXISTS ontology_mappings_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id);

ALTER TABLE control.ontology_mappings
    ADD CONSTRAINT IF NOT EXISTS ontology_mappings_property_id_fkey FOREIGN KEY (property_id) REFERENCES control.properties(id);

ALTER TABLE control.ontology_mappings
    ADD CONSTRAINT IF NOT EXISTS ontology_mappings_resource_version_id_fkey FOREIGN KEY (resource_version_id) REFERENCES control.ontology_resource_versions(id);

ALTER TABLE control.ontology_resource_versions
    ADD CONSTRAINT IF NOT EXISTS ontology_resource_versions_resource_id_fkey FOREIGN KEY (resource_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.ontology_resources
    ADD CONSTRAINT IF NOT EXISTS ontology_resources_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.pipeline_checkpoints
    ADD CONSTRAINT IF NOT EXISTS pipeline_checkpoints_pipeline_run_id_fkey FOREIGN KEY (pipeline_run_id) REFERENCES control.pipeline_runs(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_dependencies
    ADD CONSTRAINT IF NOT EXISTS pipeline_dependencies_pipeline_version_id_fkey FOREIGN KEY (pipeline_version_id) REFERENCES control.pipeline_versions(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_drafts
    ADD CONSTRAINT IF NOT EXISTS pipeline_drafts_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_materialization_rows
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_materialization_rows_run_id_output_node_id_fkey FOREIGN KEY (run_id, output_node_id) REFERENCES control.pipeline_object_materializations(run_id, output_node_id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_materializations
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_materializations_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_materializations
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_materializations_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_materializations
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_materializations_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_materializations
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_materializations_run_id_fkey FOREIGN KEY (run_id) REFERENCES control.pipeline_runs(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_membership_stage
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_membership_stage_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.pipeline_object_membership_stage
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_membership_stage_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_membership_stage
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_membership_stage_run_id_fkey FOREIGN KEY (run_id) REFERENCES control.pipeline_runs(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_memberships
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_memberships_last_seen_run_id_fkey FOREIGN KEY (last_seen_run_id) REFERENCES control.pipeline_runs(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_object_memberships
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_memberships_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.pipeline_object_memberships
    ADD CONSTRAINT IF NOT EXISTS pipeline_object_memberships_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_preview_runs
    ADD CONSTRAINT IF NOT EXISTS pipeline_preview_runs_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_run_events
    ADD CONSTRAINT IF NOT EXISTS pipeline_run_events_pipeline_run_id_fkey FOREIGN KEY (pipeline_run_id) REFERENCES control.pipeline_runs(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_run_stages
    ADD CONSTRAINT IF NOT EXISTS pipeline_run_stages_pipeline_run_id_fkey FOREIGN KEY (pipeline_run_id) REFERENCES control.pipeline_runs(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_runs
    ADD CONSTRAINT IF NOT EXISTS pipeline_runs_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id);

ALTER TABLE control.pipeline_runs
    ADD CONSTRAINT IF NOT EXISTS pipeline_runs_pipeline_version_id_fkey FOREIGN KEY (pipeline_version_id) REFERENCES control.pipeline_versions(id);

ALTER TABLE control.pipeline_runs
    ADD CONSTRAINT IF NOT EXISTS pipeline_runs_retry_of_fkey FOREIGN KEY (retry_of) REFERENCES control.pipeline_runs(id);

ALTER TABLE control.pipeline_schedules
    ADD CONSTRAINT IF NOT EXISTS pipeline_schedules_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id) ON DELETE CASCADE;

ALTER TABLE control.pipeline_versions
    ADD CONSTRAINT IF NOT EXISTS pipeline_versions_pipeline_id_fkey FOREIGN KEY (pipeline_id) REFERENCES control.pipelines(id);

ALTER TABLE control.pipelines
    ADD CONSTRAINT IF NOT EXISTS pipelines_data_source_id_fkey FOREIGN KEY (data_source_id) REFERENCES control.data_sources(id);

ALTER TABLE control.pipelines
    ADD CONSTRAINT IF NOT EXISTS pipelines_source_asset_id_fkey FOREIGN KEY (source_asset_id) REFERENCES control.data_source_assets(id);

ALTER TABLE control.pipelines
    ADD CONSTRAINT IF NOT EXISTS pipelines_workspace_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.projection_batches
    ADD CONSTRAINT IF NOT EXISTS projection_batches_pipeline_run_id_fkey FOREIGN KEY (pipeline_run_id) REFERENCES control.pipeline_runs(id) ON DELETE CASCADE;

ALTER TABLE control.projection_failures
    ADD CONSTRAINT IF NOT EXISTS projection_failures_event_id_fkey FOREIGN KEY (event_id) REFERENCES control.projection_ledger(event_id);

ALTER TABLE control.projection_fk_relations
    ADD CONSTRAINT IF NOT EXISTS projection_fk_relations_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.projection_ledger
    ADD CONSTRAINT IF NOT EXISTS projection_ledger_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.projection_operations
    ADD CONSTRAINT IF NOT EXISTS projection_operations_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.properties
    ADD CONSTRAINT IF NOT EXISTS properties_object_type_id_fkey FOREIGN KEY (object_type_id) REFERENCES control.ontology_resources(id);

ALTER TABLE control.property_versions
    ADD CONSTRAINT IF NOT EXISTS property_versions_object_type_version_id_fkey FOREIGN KEY (object_type_version_id) REFERENCES control.object_type_versions(version_id);

ALTER TABLE control.property_versions
    ADD CONSTRAINT IF NOT EXISTS property_versions_property_id_fkey FOREIGN KEY (property_id) REFERENCES control.properties(id);

ALTER TABLE control.relation_projection_state
    ADD CONSTRAINT IF NOT EXISTS relation_projection_state_ontology_id_fkey FOREIGN KEY (ontology_id) REFERENCES control.ontologies(id);

ALTER TABLE control.relation_types
    ADD CONSTRAINT IF NOT EXISTS relation_types_ontology_id_source_type_id_fkey FOREIGN KEY (ontology_id, source_type_id) REFERENCES control.object_types(ontology_id, type_id) ON DELETE CASCADE;

ALTER TABLE control.relation_types
    ADD CONSTRAINT IF NOT EXISTS relation_types_ontology_id_target_type_id_fkey FOREIGN KEY (ontology_id, target_type_id) REFERENCES control.object_types(ontology_id, type_id) ON DELETE CASCADE;

CREATE UNIQUE INDEX IF NOT EXISTS datasets_ontology_api_id_key ON control.datasets (ontology_id, api_id);

ALTER TABLE control.pipelines ADD COLUMN IF NOT EXISTS active_normalized_name character varying(240)
    GENERATED ALWAYS AS (CASE WHEN archived_at IS NULL THEN normalized_name ELSE NULL END);
CREATE UNIQUE INDEX IF NOT EXISTS pipelines_workspace_name_active_idx
    ON control.pipelines (ontology_id, active_normalized_name);

CREATE TABLE IF NOT EXISTS control.data_set (
    id character varying(32) PRIMARY KEY,
    ontology_id character varying(32) NOT NULL,
    name character varying(32) NOT NULL,
    description character varying(1024),
    fields_json clob NOT NULL,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL
);

CREATE TABLE IF NOT EXISTS control.ai_builds (
    id varchar(32) PRIMARY KEY,
    ontology_id uuid NOT NULL REFERENCES control.ontologies(id) ON DELETE CASCADE,
    revision integer NOT NULL,
    snapshot text NOT NULL,
    updated_at timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS ai_builds_ontology_updated ON control.ai_builds(ontology_id, updated_at DESC);
