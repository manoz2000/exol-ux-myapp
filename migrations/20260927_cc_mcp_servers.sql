-- requires-feature: commandCenter
-- Command Center as an MCP client (spec docs/superpowers/specs/2026-09-27-cc-mcp-client-design.md §4).
-- Additive only: three new cc_mcp_* tables. Gated on commandCenter like every migration that owns
-- cc_* objects (migration-features.test.ts); the tables stay inert while
-- features.commandCenter.mcpServers is off. The one core-table change (wv_agent_tool_calls.metadata)
-- lives in the UNGATED 20260927_agent_tool_calls_metadata.sql, for the reason 20260813_ai_audit.sql
-- gives: a gated migration must not touch core platform tables.

CREATE TABLE IF NOT EXISTS cc_mcp_servers (
  server_id uuid NOT NULL,
  name varchar(128) NOT NULL,
  slug varchar(32) NOT NULL,
  description text,
  url text NOT NULL,
  transport varchar(20) NOT NULL DEFAULT 'streamable_http',
  auth_mode varchar(20) NOT NULL DEFAULT 'none',
  credentials text,
  credentials_origin text,
  connection_revision integer NOT NULL DEFAULT 1,
  trust_annotations boolean NOT NULL DEFAULT true,
  allowed_roles text[] NOT NULL DEFAULT '{}',
  is_active boolean NOT NULL DEFAULT true,
  timeout_ms integer NOT NULL DEFAULT 30000,
  max_output_bytes integer NOT NULL DEFAULT 65536,
  server_info jsonb,
  synced_revision integer,
  sync_lease_id uuid,
  sync_lease_until timestamptz,
  last_synced_at timestamptz,
  last_sync_status varchar(10),
  last_sync_error text,
  created_at timestamptz NOT NULL DEFAULT now(),
  created_by varchar(128) NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by varchar(128) NOT NULL,
  CONSTRAINT cc_mcp_servers_pk PRIMARY KEY (server_id),
  CONSTRAINT cc_mcp_servers_slug_uq UNIQUE (slug),
  CONSTRAINT cc_mcp_servers_transport_ck CHECK (transport IN ('streamable_http', 'sse')),
  CONSTRAINT cc_mcp_servers_auth_mode_ck CHECK (auth_mode IN ('none', 'bearer', 'headers')),
  CONSTRAINT cc_mcp_servers_timeout_ck CHECK (timeout_ms BETWEEN 1000 AND 45000),
  CONSTRAINT cc_mcp_servers_output_ck CHECK (max_output_bytes BETWEEN 1024 AND 262144),
  CONSTRAINT cc_mcp_servers_sync_status_ck CHECK (last_sync_status IS NULL OR last_sync_status IN ('ok', 'error'))
);

CREATE TABLE IF NOT EXISTS cc_mcp_tools (
  server_id uuid NOT NULL REFERENCES cc_mcp_servers (server_id) ON DELETE CASCADE,
  tool_name varchar(128) NOT NULL,
  title varchar(200),
  description text,
  input_schema jsonb NOT NULL,
  output_schema jsonb,
  annotations jsonb NOT NULL DEFAULT '{}',
  accepted_annotations jsonb NOT NULL DEFAULT '{}',
  annotations_pending boolean NOT NULL DEFAULT false,
  schema_hash varchar(64) NOT NULL,
  status varchar(10) NOT NULL DEFAULT 'active',
  changed_at timestamptz,
  policy varchar(10),
  first_seen_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  -- NOT NULL + default: postDataSource's optimistic lock refuses to update a row whose updated_at is
  -- null (postDataSource.ts:1193), so a freshly synced tool must already carry one (plan review P2-3).
  -- Sync never touches these two; they record the last ADMIN edit (policy / Accept change).
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by varchar(128) NOT NULL DEFAULT 'mcp-sync',
  CONSTRAINT cc_mcp_tools_pk PRIMARY KEY (server_id, tool_name),
  CONSTRAINT cc_mcp_tools_status_ck CHECK (status IN ('active', 'removed')),
  CONSTRAINT cc_mcp_tools_policy_ck CHECK (policy IS NULL OR policy IN ('auto', 'approval', 'off'))
);

CREATE TABLE IF NOT EXISTS cc_mcp_tool_approvals (
  approval_id varchar(128) NOT NULL,
  tool_call_id varchar(128) NOT NULL,
  app_id varchar(128) NOT NULL,
  chat_id uuid NOT NULL,
  message_id uuid NOT NULL,
  user_name varchar(128) NOT NULL,
  domain_id uuid NOT NULL,
  server_id uuid NOT NULL,
  tool_name varchar(128) NOT NULL,
  model_tool_name varchar(64) NOT NULL,
  connection_revision integer NOT NULL,
  schema_hash varchar(64) NOT NULL,
  input_digest varchar(64) NOT NULL,
  status varchar(12) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  decided_at timestamptz,
  completed_at timestamptz,
  CONSTRAINT cc_mcp_tool_approvals_pk PRIMARY KEY (approval_id),
  CONSTRAINT cc_mcp_tool_approvals_status_ck CHECK (
    status IN ('pending', 'approved', 'denied', 'executing', 'succeeded', 'failed', 'unknown', 'expired')
  )
);
CREATE INDEX IF NOT EXISTS cc_mcp_tool_approvals_chat_status_n1 ON cc_mcp_tool_approvals (chat_id, status);
CREATE INDEX IF NOT EXISTS cc_mcp_tool_approvals_server_status_n2 ON cc_mcp_tool_approvals (server_id, status);

