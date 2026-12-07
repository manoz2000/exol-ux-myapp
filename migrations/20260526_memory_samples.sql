/* Copyright (c) 2024-present Wayvo Corp. */

-- Migration: Add wv_memory_samples for durable process-memory trend data.
--
-- Periodic samples (one per node per ~5 min) plus occasional 'crash' rows
-- recovered from on-disk JSON dumps written by the OOM recorder. Use to
-- reconstruct the runway to an OOM after the fact and correlate with jobs,
-- deployments, and user activity.
--
-- Idempotent: safe to run multiple times.

CREATE TABLE IF NOT EXISTS wv_memory_samples (
  sample_id            BIGSERIAL    PRIMARY KEY,
  app_id               VARCHAR(32)  NOT NULL,
  node_id              VARCHAR(128) NOT NULL,
  pid                  INTEGER      NOT NULL,
  ts                   TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
  uptime_sec           INTEGER      NOT NULL,
  sample_kind          VARCHAR(16)  NOT NULL DEFAULT 'periodic', -- 'periodic' | 'crash'

  rss_mb               INTEGER      NOT NULL,
  heap_used_mb         INTEGER      NOT NULL,
  heap_total_mb        INTEGER      NOT NULL,
  external_mb          INTEGER      NOT NULL,
  array_buffers_mb     INTEGER      NOT NULL,

  cpu_usage_pct        REAL,

  pg_writable_total    SMALLINT,
  pg_writable_idle     SMALLINT,
  pg_writable_waiting  SMALLINT,
  pg_readonly_total    SMALLINT,
  pg_readonly_idle     SMALLINT,
  pg_readonly_waiting  SMALLINT,

  sse_clients          SMALLINT,

  -- Free-form bag for things we don't want their own columns yet:
  -- channel breakdown, GC stats, crash error/stack, etc.
  extra                JSONB
);

-- Trend queries: "show me the last hour for app X"
CREATE INDEX IF NOT EXISTS idx_memory_samples_app_ts
  ON wv_memory_samples (app_id, ts DESC);

-- Per-node forensic: "what did node N look like leading up to its crash"
CREATE INDEX IF NOT EXISTS idx_memory_samples_node_ts
  ON wv_memory_samples (app_id, node_id, pid, ts DESC);

-- Surface crash rows fast without scanning periodic samples
CREATE INDEX IF NOT EXISTS idx_memory_samples_crashes
  ON wv_memory_samples (app_id, ts DESC)
  WHERE sample_kind = 'crash';
