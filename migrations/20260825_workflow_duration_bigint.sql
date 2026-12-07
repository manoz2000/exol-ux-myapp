-- Migration: 20260825_workflow_duration_bigint.sql
--
-- Workflow duration is wall-clock milliseconds from started_at, including time spent
-- paused (approval gates, sleep, wait events). PostgreSQL integer max is 2_147_483_647
-- (~24.8 days). A paused PO approval that resumes after that overflows:
--   value "9601509451" is out of range for type integer
-- Widen both duration columns so long-paused executions can be marked complete.

ALTER TABLE wv_workflow_executions
  ALTER COLUMN duration TYPE bigint;

ALTER TABLE wv_workflow_execution_logs
  ALTER COLUMN duration TYPE bigint;
