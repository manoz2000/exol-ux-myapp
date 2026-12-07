-- Migration: 20261009_flow_board_crons.sql
-- requires-feature: flow
--
-- A board can start step 1 on more than one cron. The soonest of them is still
-- wv_flow_board.next_run_at. schedule_cron stays the first expression so a board
-- with any cron remains visible to the existing due-board predicate.

ALTER TABLE wv_flow_board
  ADD COLUMN schedule_crons jsonb NOT NULL DEFAULT '[]'::jsonb;

UPDATE wv_flow_board
   SET schedule_crons = jsonb_build_array(schedule_cron)
 WHERE schedule_cron IS NOT NULL
   AND btrim(schedule_cron) <> '';

COMMENT ON COLUMN wv_flow_board.schedule_crons IS
  'JSON array of cron expressions. Each one can queue step 1. Empty means the board starts only from Run now. next_run_at is the soonest of them. schedule_cron mirrors the first entry.';
