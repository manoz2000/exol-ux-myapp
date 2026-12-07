-- Migration: 20260903_metrics.sql
-- requires-feature: metrics
--
-- Metrics registry (spec: docs/superpowers/specs/2026-09-03-metrics-registry-design.md §5).
-- Code is the source of truth; `wv_metrics` is a projection synced at boot so retrieval,
-- usage stats, skip feedback, and the future result cache have a stable parent row.
-- Additive only — safe for schemas shared by several apps on different core versions.
--
-- The `embedding vector(768)` column and its HNSW index are NOT here: pgvector is only provisioned
-- on Command-Center-enabled deployments, and an ungated `vector(768)` would fail this statement —
-- and therefore boot, since `migrate()` exits on a failed statement — on every app without CC.
-- They live in the gated companion file `20260903_metrics_embedding.sql`
-- (`-- requires-feature: commandCenter`), which runs only where pgvector exists.
--
-- Deliberately NOT feature-gated. `wv_metrics` is a `wv_` platform table, not a `cc_` one: every
-- metric page reads/writes it (usage_count, last_used_at) regardless of whether Command Center is
-- enabled, and CC is disabled by default (`features.commandCenter.enabled`). Gating this migration
-- behind `features.commandCenter` would mean the metric pages 500 on a missing relation for every
-- deployment that hasn't turned CC on. The two Command-Center-offering columns below are named
-- without a `cc_` prefix for the same reason `wv_chat.domain_id` isn't `wv_chat.cc_domain_id`
-- (see `20260813_ai_audit.sql`) — and so this file doesn't trip the "touches cc_ tables" gate check.
--
-- Scoped by `app_id` (`getConfig(...).appId`, the same namespacing `wv_rate_limit_buckets` uses).
-- Several consuming apps share one Postgres schema and each carries its own `ServerConfig.metrics`,
-- so a globally-keyed table would let one app's boot sync deactivate every other app's rows, and
-- two apps' same-id metrics would overwrite each other's definition and usage counts.

CREATE TABLE IF NOT EXISTS wv_metrics (
  app_id           varchar(64) NOT NULL,
  metric_id        varchar(128) NOT NULL,
  name             varchar(256) NOT NULL,
  description      text NOT NULL,
  columns          jsonb NOT NULL,
  params_schema    jsonb NOT NULL,
  render           jsonb NOT NULL,
  roles            text[] NOT NULL DEFAULT '{}',
  domains          text[],                    -- NULL when not offered to Command Center; '{*}' = all
  synonyms         text[] NOT NULL DEFAULT '{}',
  query_kind       varchar(8) NOT NULL,
  query_text       text NOT NULL,
  definition_hash  varchar(64) NOT NULL,
  description_hash varchar(64) NOT NULL,
  is_active        boolean NOT NULL DEFAULT true,
  usage_count      integer NOT NULL DEFAULT 0,
  last_used_at     timestamptz,
  first_seen_at    timestamptz NOT NULL DEFAULT now(),
  last_synced_at   timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (app_id, metric_id)
);

-- One row per metric the model was offered and chose to skip in favour of SQL (spec §5.3).
CREATE TABLE IF NOT EXISTS wv_metric_skips (
  skip_id     uuid PRIMARY KEY,
  app_id      varchar(64) NOT NULL,
  metric_id   varchar(128) NOT NULL,
  domain_id   uuid,
  chat_id     uuid,
  message_id  uuid,
  user_name   varchar(128) NOT NULL,
  question    text NOT NULL,
  reason      text NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (app_id, metric_id) REFERENCES wv_metrics(app_id, metric_id)
);

CREATE INDEX IF NOT EXISTS wv_metric_skips_metric_idx ON wv_metric_skips (app_id, metric_id, created_at DESC);
