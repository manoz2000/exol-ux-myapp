-- Migration: 20260824_compliance_exports.sql
-- requires-feature: commandCenter
--
-- Primitive #19 (compliance-ready audit export). Moved into core from metro-one-cc, where it
-- had lived as an app-owned migration (`20260515_compliance_exports.sql`) even though every
-- reader and writer of the table ships in core: `requestComplianceExport` /
-- `getComplianceExportStatus` and the `processComplianceExports` job. Owning the schema next to
-- the code that uses it means core-wide sweeps can actually see this table — the UUIDv7 sweep in
-- `20260822_drop_random_uuid_defaults.sql` missed it precisely because it did not.
--
-- Re-versioned rather than moved under its old name on purpose. Adding the `requires-feature`
-- line changes the file's content, and `run-migrations.ts` hard-exits on a checksum mismatch for
-- any already-applied migration — a check that runs before feature gating, so it fires even for
-- files that end up gated-and-skipped. Under a new version, databases that already ran the May
-- file keep a `20260515 / compliance_exports` row with no matching file on disk, which the
-- checksum loop skips entirely. Every statement below is idempotent, so re-running against those
-- databases is a no-op.
--
-- (a) Seed the `compliance` RBAC role. Holders can request and download tenant-scoped audit
--     exports (AI invocations, tool calls, workflow approvals, message votes). Tenant scope is
--     inferred from the caller's session; a compliance user cannot read another tenant's data.
--     Seeded under app_id='core' to match the convention from 20251117_add_app_id.sql; consuming
--     apps seed their own copy at their own app_id via their seed migrations.
--
-- (b) Create `wv_compliance_exports` — the job-tracking table for async export requests. One row
--     per requested export; the cron-scheduled `processComplianceExports` job picks up
--     `status='queued'` rows, streams the four entities to JSONL, zips them, uploads to S3, and
--     writes back the signed URL + expiry.
--
--     `id` is declared with no default: ids are supplied by the application as time-ordered
--     UUIDv7 via `generateUUID()`. An INSERT that forgets the id fails loudly instead of silently
--     minting an unsortable v4. See `src/lib/core/common/uuid.ts` and the gate in
--     `src/lib/core/common/__tests__/uuid-v7-coverage.test.ts`.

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
  id                      uuid PRIMARY KEY,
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

-- Databases created by metro-one-cc's 20260515_compliance_exports.sql already have this table,
-- and their `id` still carries the random-v4 default that CREATE TABLE above no longer sets.
ALTER TABLE wv_compliance_exports ALTER COLUMN id DROP DEFAULT;

CREATE INDEX IF NOT EXISTS wv_compliance_exports_app_idx
  ON wv_compliance_exports (app_id, created_at DESC);
CREATE INDEX IF NOT EXISTS wv_compliance_exports_status_idx
  ON wv_compliance_exports (status, created_at)
  WHERE status IN ('queued', 'running');
