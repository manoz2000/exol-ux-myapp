-- Migration: 20260825_flow_int_to_bigint.sql
-- requires-feature: flow
--
-- Flow duration_ms is wall-clock milliseconds from started_at. PostgreSQL integer max is
-- 2_147_483_647 (~24.8 days). A stale run finalized after that, or maxRunDurationMinutes raised
-- above ~35k, overflows the column and the `(EXTRACT(EPOCH ...) * 1000)::integer` casts.
-- Row counters (rows_read and siblings, step row_count) are ETL totals; a large full refresh
-- can exceed 2.1B. PKs on these tables are already bigint — widen the counters to match.

ALTER TABLE wv_flow_run
  ALTER COLUMN duration_ms TYPE bigint,
  ALTER COLUMN rows_read TYPE bigint,
  ALTER COLUMN rows_staged TYPE bigint,
  ALTER COLUMN rows_upserted TYPE bigint,
  ALTER COLUMN rows_deleted TYPE bigint,
  ALTER COLUMN rows_rejected TYPE bigint;

ALTER TABLE wv_flow_run_step
  ALTER COLUMN duration_ms TYPE bigint,
  ALTER COLUMN row_count TYPE bigint;
