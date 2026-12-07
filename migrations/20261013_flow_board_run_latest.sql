-- Migration: 20261013_flow_board_run_latest.sql
-- requires-feature: flow
--
-- The Boards page asks for the newest run of each board on every poll. The lookup is
-- `app_id` + `board_id`, then `started_at DESC LIMIT 1`.

CREATE INDEX wv_flow_board_run_n2 ON wv_flow_board_run (app_id, board_id, started_at DESC);
