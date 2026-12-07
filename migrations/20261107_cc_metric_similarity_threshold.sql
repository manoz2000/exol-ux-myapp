-- Migration: 20261107_cc_metric_similarity_threshold.sql
-- requires-feature: commandCenter
--
-- Raises the metric retrieval threshold from 0.45 to 0.6 (DEFAULT_PROPOSALS_RETRIEVAL in
-- cc-retrieval-settings.ts). With the bundled embedding model an unrelated question scores ~0.5
-- against every metric, so 0.45 offered unrelated metrics on nearly every turn. Only rows still
-- at the old default move; a value an admin chose is kept.

ALTER TABLE cc_retrieval_settings
  ALTER COLUMN proposals_metric_similarity_threshold SET DEFAULT 0.6;

UPDATE cc_retrieval_settings
   SET proposals_metric_similarity_threshold = 0.6
 WHERE proposals_metric_similarity_threshold = 0.45;
