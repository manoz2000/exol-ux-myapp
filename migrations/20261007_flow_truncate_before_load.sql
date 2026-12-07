-- Migration: 20261007_flow_truncate_before_load.sql
-- requires-feature: flow
--
-- Optional replace load. Off by default, so a run keeps upserting into the rows already in the
-- target. On, a full run truncates that table and then loads the source into it.

ALTER TABLE wv_flow_stream
  ADD COLUMN truncate_before_load boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN wv_flow_stream.truncate_before_load IS
  'Per-stream opt-in: each full run truncates the target table, then loads the source into it. Off by default — a run upserts and leaves existing target rows in place. Allowed only for target_kind = connection_target and flow_mode = full_refresh. An incremental stream keeps its cursor, so emptying the target would leave only the rows changed since that cursor.';

-- The `= false` disjunct is load-bearing: without it every staging or incremental stream would
-- have to satisfy the positive case.
ALTER TABLE wv_flow_stream
  ADD CONSTRAINT wv_flow_stream_ck_truncate_before_load
  CHECK (
    truncate_before_load = false
    OR (target_kind = 'connection_target' AND flow_mode = 'full_refresh')
  );
