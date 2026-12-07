-- Migration: 20261026_flow_schedule_blackout.sql
-- requires-feature: flow
--
-- Weekly recurring "do not run between" window on stream and board schedules.
-- Shape: { startWeekday, startTime, endWeekday, endTime } with weekday 0=Sunday..6=Saturday
-- and HH:mm times in schedule_timezone. Null means no blackout.

ALTER TABLE wv_flow_stream
  ADD COLUMN schedule_blackout jsonb NULL;

ALTER TABLE wv_flow_board
  ADD COLUMN schedule_blackout jsonb NULL;

COMMENT ON COLUMN wv_flow_stream.schedule_blackout IS
  'Weekly do-not-run window in schedule_timezone: {startWeekday, startTime, endWeekday, endTime}. Null means no blackout. Half-open: start inclusive, end exclusive.';

COMMENT ON COLUMN wv_flow_board.schedule_blackout IS
  'Weekly do-not-run window in schedule_timezone: {startWeekday, startTime, endWeekday, endTime}. Null means no blackout. Does not cover member streams that have their own cron.';
