-- Migration: 20261009_flow_insert_every_row.sql
-- requires-feature: flow
--
-- Optional append load. Off by default, so a run keeps one row per source id. On, each run
-- inserts every row the source returns, and the next run inserts them again.

ALTER TABLE wv_flow_stream
  ADD COLUMN insert_every_row boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN wv_flow_stream.insert_every_row IS
  'Per-stream opt-in: each run inserts every row the source returns, including identical copies, and the next run inserts them again. Off by default — a run upserts one row per source id. Allowed only for target_kind = connection_target and flow_mode = full_refresh, and only when delete_config is absent or mode none. With truncate_before_load, a fresh run empties the target and then inserts.';

-- The `= false` disjunct is load-bearing: without it every staging or incremental stream would
-- have to satisfy the positive case.
ALTER TABLE wv_flow_stream
  ADD CONSTRAINT wv_flow_stream_ck_insert_every_row
  CHECK (
    insert_every_row = false
    OR (
      target_kind = 'connection_target'
      AND flow_mode = 'full_refresh'
      AND (
        delete_config IS NULL
        OR COALESCE(delete_config->>'mode', 'none') = 'none'
      )
    )
  );
