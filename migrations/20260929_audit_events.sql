-- Audit log (spec docs/superpowers/specs/2026-09-28-audit-log-design.md §5).
-- Append-only structured audit events. Not feature-gated: core's own events always record, and the
-- DDL is purely additive, so it is safe on the shared metro-one schema. Ownership and grants are the
-- DBA's (§10.2); this migration never creates roles, changes ownership or grants privileges.

CREATE TABLE IF NOT EXISTS wv_audit_events (
  id                 uuid         NOT NULL,
  occurred_at        timestamptz  NOT NULL DEFAULT now(),
  app_id             varchar(128) NOT NULL,
  tenant_id          varchar(128),

  category           varchar(40)  NOT NULL,
  action             varchar(100) NOT NULL,
  result             varchar(10)  NOT NULL,

  actor_type         varchar(20)  NOT NULL,
  actor_subtype      varchar(40),
  actor_id           varchar(128),
  actor_label        varchar(255) NOT NULL,

  on_behalf_of_type  varchar(40),
  on_behalf_of_id    varchar(128),
  on_behalf_of_label varchar(255),

  target_type        varchar(60),
  target_id          varchar(128),
  target_label       varchar(255),

  context_type       varchar(40),
  context_id         varchar(128),
  context_code       varchar(128),
  context_label      varchar(255),

  changes            jsonb,
  details            jsonb,

  ip_address         inet,
  user_agent         varchar(512),
  session_id         varchar(128),
  request_id         varchar(64),

  PRIMARY KEY (id),
  CONSTRAINT wv_audit_events_result_chk     CHECK (result IN ('success', 'failure', 'denied')),
  CONSTRAINT wv_audit_events_actor_type_chk CHECK (actor_type IN ('user', 'system', 'agent', 'integration')),
  CONSTRAINT wv_audit_events_action_chk     CHECK (action ~ '^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$'),
  CONSTRAINT wv_audit_events_changes_chk    CHECK (changes IS NULL OR jsonb_typeof(changes) = 'array'),
  CONSTRAINT wv_audit_events_details_chk    CHECK (details IS NULL OR jsonb_typeof(details) = 'object')
);

CREATE INDEX IF NOT EXISTS wv_audit_events_scope_time_idx
  ON wv_audit_events (app_id, tenant_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS wv_audit_events_actor_idx
  ON wv_audit_events (app_id, tenant_id, actor_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS wv_audit_events_on_behalf_idx
  ON wv_audit_events (app_id, tenant_id, on_behalf_of_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS wv_audit_events_context_idx
  ON wv_audit_events (app_id, tenant_id, context_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS wv_audit_events_action_idx
  ON wv_audit_events (app_id, tenant_id, action, occurred_at DESC);
CREATE INDEX IF NOT EXISTS wv_audit_events_target_idx
  ON wv_audit_events (app_id, tenant_id, target_type, target_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS wv_audit_events_request_idx
  ON wv_audit_events (app_id, tenant_id, request_id) WHERE request_id IS NOT NULL;

-- Append-only guard, same function as the AI audit tables (20260813_ai_audit.sql).
DROP TRIGGER IF EXISTS wv_audit_events_immutable ON wv_audit_events;
CREATE TRIGGER wv_audit_events_immutable
  BEFORE UPDATE OR DELETE ON wv_audit_events
  FOR EACH ROW EXECUTE FUNCTION wayvo_block_audit_mutation();

-- Default authorization (§7.3): view needs audit_viewer; export needs audit_viewer AND audit_exporter.
-- The generic admin role implies neither.
INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by,
                     updated_at, updated_by, start_date, app_id)
VALUES (
  'audit_viewer',
  'Audit Log Viewer',
  'Can view the audit log of their organization.',
  NOW(), 'system', NOW(), 'system', NOW(), 'core'
)
ON CONFLICT (role_code) DO NOTHING;

INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by,
                     updated_at, updated_by, start_date, app_id)
VALUES (
  'audit_exporter',
  'Audit Log Exporter',
  'Can export the audit log (also needs Audit Log Viewer).',
  NOW(), 'system', NOW(), 'system', NOW(), 'core'
)
ON CONFLICT (role_code) DO NOTHING;
