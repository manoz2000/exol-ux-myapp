-- Wave 1, Commit 3 — Primitive #19 (compliance-ready audit export).
--
-- (a) Seed the new `compliance` RBAC role. Holders can request and
--     download tenant-scoped audit exports (invocations + tool calls +
--     workflow approvals + message votes). Tenant scope is inferred from
--     the caller's session; a compliance user cannot read another
--     tenant's data.
--
--     We seed under app_id='core' to match the convention from
--     20251117_add_app_id.sql; consuming apps (cop/tim/vm) seed their
--     own copy of the role at their own app_id via their seed
--     migrations.
--
-- (b) Create `wv_compliance_exports` — the job-tracking table for async
--     export requests. One row per requested export; the cron-scheduled
--     `processComplianceExports` job picks up `status='queued'` rows,
--     streams the four entities to JSONL, zips them, uploads to S3,
--     and writes back the signed URL + expiry.

INSERT INTO wv_roles(role_code, role_name, description, created_at, created_by,
                     updated_at, updated_by, start_date, app_id)
VALUES (
  'compliance',
  'Compliance',
  'Can request and download tenant-scoped audit exports (AI invocations, tool calls, approvals, votes).',
  NOW(), 'system', NOW(), 'system', NOW(), 'core'
)
ON CONFLICT (role_code) DO NOTHING;

CREATE TABLE IF NOT EXISTS wv_compliance_exports (
  id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id                  varchar(128) NOT NULL,
  period_start            timestamptz NOT NULL,
  period_end              timestamptz NOT NULL,
  requested_by            varchar(128) NOT NULL,
  -- queued: row exists, the cron handler hasn't picked it up yet
  -- running: handler is actively assembling the bundle
  -- ready: bundle uploaded; signed_url valid until signed_url_expires_at
  -- failed: handler hit a fatal error; see `error`
  -- expired: signed_url_expires_at has passed; bundle may still be in S3
  --          but the URL is gone. (Today this is set lazily on read.)
  status                  varchar(20) NOT NULL DEFAULT 'queued',
  s3_key                  text,
  signed_url              text,
  signed_url_expires_at   timestamptz,
  manifest_sha256         varchar(64),
  row_counts              jsonb,        -- {invocations, tool_calls, approvals, votes}
  error                   text,
  created_at              timestamptz NOT NULL DEFAULT now(),
  started_at              timestamptz,
  completed_at            timestamptz,
  CONSTRAINT wv_compliance_exports_period_valid CHECK (period_end > period_start),
  CONSTRAINT wv_compliance_exports_status_valid
    CHECK (status IN ('queued', 'running', 'ready', 'failed', 'expired'))
);

CREATE INDEX IF NOT EXISTS wv_compliance_exports_app_idx
  ON wv_compliance_exports (app_id, created_at DESC);
CREATE INDEX IF NOT EXISTS wv_compliance_exports_status_idx
  ON wv_compliance_exports (status, created_at)
  WHERE status IN ('queued', 'running');
