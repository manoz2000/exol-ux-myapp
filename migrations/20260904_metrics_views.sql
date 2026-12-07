-- Migration: 20260904_metrics_views.sql
-- requires-feature: metrics
--
-- Alternate views a metric offers besides its default render (spec §4.1 `views`, §7.2). Mirrors
-- `allowedMetricViews(def)` from the code registry — the author's explicit list, or every view the
-- columns can support — so the catalog row carries the same offer the chat prompt advertises and
-- `runMetric` enforces. Additive only; the sync rewrites it on every boot.
ALTER TABLE wv_metrics ADD COLUMN IF NOT EXISTS views text[] NOT NULL DEFAULT '{}';
