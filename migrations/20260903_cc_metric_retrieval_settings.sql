-- Migration: 20260903_cc_metric_retrieval_settings.sql
-- requires-feature: commandCenter
--
-- Admin knobs for per-turn metric retrieval (spec §10.1): top-K metrics offered and the cosine
-- threshold below which a metric is not offered (literal name hits bypass it). Defaults match
-- DEFAULT_PROPOSALS_RETRIEVAL in cc-retrieval-settings.ts.

ALTER TABLE cc_retrieval_settings
  ADD COLUMN IF NOT EXISTS proposals_max_metrics integer DEFAULT 5 NOT NULL;
ALTER TABLE cc_retrieval_settings
  ADD COLUMN IF NOT EXISTS proposals_metric_similarity_threshold numeric(5,4) DEFAULT 0.45 NOT NULL;
