-- Migration: 20260903_metrics_embedding.sql
-- requires-feature: metrics, commandCenter
--
-- Two features, and the list is a conjunction: this file runs only when BOTH are on. It needs
-- `wv_metrics` to exist (created by the `metrics`-gated `20260903_metrics.sql`) AND pgvector to be
-- provisioned, which only a Command Center deployment does.
--
-- The Command-Center half of the metrics registry (spec §5.2): the retrieval embedding for
-- `wv_metrics` and its HNSW index.
--
-- Split out of `20260903_metrics.sql` because only Command-Center-enabled deployments provision
-- the pgvector extension (see `20260319_command_center.sql`). `vector(768)` in the ungated file
-- would fail on every app without CC (`cdsw`, `donezie`, …), and `migrate()` hard-exits on a
-- failed statement, so those apps would not boot at all. The base table stays ungated — the
-- metric pages read and write `usage_count`/`last_used_at` regardless of CC — and only the
-- vector column is deferred to deployments that can actually hold one.
--
-- `syncMetrics` mirrors this split: when Command Center is off it issues INSERT/UPDATE statements
-- that never mention `embedding`, so a missing column is not an error.
--
-- Uses unqualified `vector`; set WAYVO_PG_SEARCH_PATH when pgvector lives outside public.

ALTER TABLE wv_metrics ADD COLUMN IF NOT EXISTS embedding vector(768);

CREATE INDEX IF NOT EXISTS wv_metrics_embedding_idx
  ON wv_metrics USING hnsw (embedding vector_cosine_ops) WITH (m = 16, ef_construction = 64);
